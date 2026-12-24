module Skipper
  # Reconciles the sheet with the discovered test IDs: deletes stale rows (opt-in), appends new ones.
  class Writer
    def initialize(config)
      @config = config
      @client = SheetsClient.new(config, writable: true)
    end

    def sync(discovered_ids)
      Log.log("syncing #{discovered_ids.size} discovered test IDs")
      return if (plan = plan(discovered_ids, announce: true)).values_at(:delete, :add).all?(&:empty?)

      # Another job may have changed the sheet since that read: re-read right before writing.
      plan = plan(discovered_ids, announce: false)
      svc = plan[:service]
      primary = plan[:primary]

      unless plan[:delete].empty?
        requests = plan[:delete].sort.reverse.map do |row| # reverse: avoid index shifting
          Google::Apis::SheetsV4::Request.new(delete_dimension: Google::Apis::SheetsV4::DeleteDimensionRequest.new(
            range: Google::Apis::SheetsV4::DimensionRange.new(sheet_id: primary.sheet_id, dimension: "ROWS", start_index: row, end_index: row + 1)
          ))
        end
        svc.batch_update_spreadsheet(@config.spreadsheet_id,
                                     Google::Apis::SheetsV4::BatchUpdateSpreadsheetRequest.new(requests: requests))
        Log.log("deleted #{plan[:delete].size} rows from spreadsheet")
      end

      unless plan[:add].empty?
        values = plan[:add].map { |id| Array.new(primary.header.size, "").tap { |r| r[plan[:id_idx]] = id } }
        svc.append_spreadsheet_value(@config.spreadsheet_id, primary.sheet_name,
                                     Google::Apis::SheetsV4::ValueRange.new(values: values),
                                     value_input_option: "RAW")
        Log.log("appended #{plan[:add].size} new test IDs to spreadsheet")
      end
    end

    def plan(discovered_ids, announce:)
      result = @client.fetch_all
      primary = result.primary
      id_idx = primary.header.index(@config.test_id_column) or
        raise ArgumentError, "column #{@config.test_id_column.inspect} not found in sheet #{primary.sheet_name.inspect}"

      discovered = discovered_ids.map { |i| TestId.normalize(i) }.to_set
      owned_files = Set.new
      owned_bases = Set.new
      discovered.each do |nid|
        next unless (sep = nid.index(" > "))

        owned_files << nid[0, sep]
        owned_bases << File.basename(nid[0, sep])
      end

      # result.entries includes the reference sheets: an id listed there is not appended.
      existing = (primary.entries + result.entries).to_set { |e| TestId.normalize(e.test_id) }
      rows = Writer.stale_rows(primary.entries, owned_files, owned_bases, discovered)
      if !rows.empty? && ENV.fetch("SKIPPER_SYNC_ALLOW_DELETE", "false").downcase != "true"
        if announce
          Log.warn_("#{rows.size} orphaned row(s) found but not deleted. Set SKIPPER_SYNC_ALLOW_DELETE=true to prune them.")
        end
        rows = []
      end

      { primary: primary, service: result.service, id_idx: id_idx, delete: rows,
        add: discovered_ids.reject { |i| existing.include?(TestId.normalize(i)) } }
    end

    # 0-based sheet row indexes to delete (row 0 is the header); uses each entry's real row.
    def self.stale_rows(entries, owned_files, owned_bases, discovered)
      entries.filter_map do |e|
        nid = TestId.normalize(e.test_id)
        next e.row unless (sep = nid.index(" > ")) # malformed row: clean up unconditionally

        file = nid[0, sep]
        owned = owned_files.include?(file) || (!file.include?("/") && owned_bases.include?(file))
        e.row if owned && !discovered.include?(nid)
      end
    end
  end
end
