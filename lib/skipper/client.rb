require "json"
require "stringio"
require "time"
require "date"
require "google/apis/sheets_v4"
require "googleauth"

module Skipper
  TestEntry = Struct.new(:test_id, :disabled_until, :notes, :row, :details, keyword_init: true)
  SheetFetchResult = Struct.new(:sheet_name, :sheet_id, :header, :entries, keyword_init: true)
  FetchAllResult = Struct.new(:primary, :entries, :service, keyword_init: true)

  class SheetsClient
    SCOPE = "https://www.googleapis.com/auth/spreadsheets".freeze
    READONLY_SCOPE = "https://www.googleapis.com/auth/spreadsheets.readonly".freeze

    # writable: nil follows SKIPPER_MODE (write scope only in sync mode).
    def initialize(config, writable: nil)
      @config = config
      @writable = writable.nil? ? Skipper.sync? : writable
    end

    def scope = @writable ? SCOPE : READONLY_SCOPE

    def fetch_all
      svc = Google::Apis::SheetsV4::SheetsService.new
      svc.authorization = authorization
      spreadsheet = svc.get_spreadsheet(@config.spreadsheet_id)

      primary_name = @config.sheet_name.to_s.empty? ? spreadsheet.sheets&.first&.properties&.title.to_s : @config.sheet_name
      primary = fetch_sheet(svc, primary_name, spreadsheet)
      merged = SheetsClient.merge_entries([], primary.entries)

      @config.reference_sheets.each do |name|
        merged = SheetsClient.merge_entries(merged, fetch_sheet(svc, name, spreadsheet).entries)
      rescue StandardError => e
        Log.warn_("cannot fetch reference sheet #{name.inspect}: #{e.message}")
      end

      FetchAllResult.new(primary: primary, entries: merged, service: svc)
    end

    # Keeps the most restrictive (latest) disabled_until per normalized ID.
    def self.merge_entries(existing, incoming)
      result = existing.dup
      idx = result.each_with_index.to_h { |e, i| [TestId.normalize(e.test_id), i] }
      incoming.each do |e|
        nid = TestId.normalize(e.test_id)
        if idx.key?(nid)
          cur = result[idx[nid]]
          if e.disabled_until && (cur.disabled_until.nil? || e.disabled_until > cur.disabled_until)
            result[idx[nid]] = cur.dup.tap do |c|
              c.disabled_until = e.disabled_until
              c.details = e.details
            end
          end
        else
          idx[nid] = result.size
          result << e
        end
      end
      result
    end

    # YYYY-MM-DD only. Returns UTC midnight of the following day: disabled through the whole day.
    def self.parse_date(str, row_num = 0)
      raw = str.to_s.strip
      return nil if raw.empty?

      m = /\A(\d{4})-(\d{2})-(\d{2})\z/.match(raw)
      unless m && Date.valid_date?(m[1].to_i, m[2].to_i, m[3].to_i)
        loc = row_num.positive? ? "row #{row_num}: " : ""
        raise ArgumentError, "[skipper] #{loc}invalid disabledUntil #{raw.inspect}. Use YYYY-MM-DD."
      end
      Time.utc(m[1].to_i, m[2].to_i, m[3].to_i) + 86_400
    end

    private

    def authorization
      # A pre-issued token (e.g. GitHub OIDC + Workload Identity Federation) replaces the key.
      token = ENV["SKIPPER_ACCESS_TOKEN"]
      return Signet::OAuth2::Client.new(access_token: token) unless token.to_s.empty?

      Google::Auth::ServiceAccountCredentials.make_creds(
        json_key_io: StringIO.new(@config.credentials.resolve), scope: scope
      )
    end

    def fetch_sheet(svc, sheet_name, spreadsheet)
      tab = spreadsheet.sheets.to_a.find { |s| s.properties.title == sheet_name }
      unless tab
        names = spreadsheet.sheets.to_a.map { |s| s.properties.title.inspect }.join(", ")
        raise ArgumentError, "[skipper] sheet #{sheet_name.inspect} not found in the spreadsheet. Available sheets: #{names}."
      end
      sheet_id = tab.properties.sheet_id.to_i
      values = svc.get_spreadsheet_values(@config.spreadsheet_id, sheet_name).values || []
      return SheetFetchResult.new(sheet_name: sheet_name, sheet_id: sheet_id, header: [], entries: []) if values.empty?

      header = values[0].map(&:to_s)
      id_idx = header.index(@config.test_id_column)
      until_idx = header.index(@config.disabled_until_column)
      notes_idx = header.index("notes")
      raise ArgumentError, "column #{@config.test_id_column.inspect} not found in sheet #{sheet_name.inspect}" unless id_idx

      # Optional columns that describe a quarantine, shown in the report.
      detail_idx = { "owner" => @config.owner_column, "issue" => @config.issue_column, "reason" => @config.reason_column }
                   .transform_values { |name| header.index(name) }.compact

      entries = []
      values.drop(1).each_with_index do |row, i|
        test_id = row[id_idx].to_s.strip
        next if test_id.empty?

        until_at = nil
        raw = until_idx && row[until_idx]
        if raw && !raw.to_s.strip.empty?
          begin
            until_at = SheetsClient.parse_date(raw, i + 2)
          rescue ArgumentError => e
            # Keep the row (enabled) so sync does not re-add it; never poison the load.
            Log.alert("sheet #{sheet_name.inspect}: #{e.message} The test #{test_id.inspect} is not quarantined.")
          end
        end
        notes = notes_idx ? row[notes_idx].to_s : ""
        details = detail_idx.transform_values { |j| row[j].to_s.strip }.reject { |_, v| v.empty? }
        entries << TestEntry.new(test_id: test_id, disabled_until: until_at, notes: notes, row: i + 1, details: details)
      end
      Log.log("fetched #{entries.size} entries from sheet #{sheet_name.inspect}")
      SheetFetchResult.new(sheet_name: sheet_name, sheet_id: sheet_id, header: header, entries: entries)
    end
  end
end
