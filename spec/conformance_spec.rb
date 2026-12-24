# Runs conformance/cases.json, shared by every Skipper port (master copy: get-skipper/skipper).
require "spec_helper"
require "json"
require "tmpdir"

RSpec.describe "conformance" do
  cases = JSON.parse(File.read(File.expand_path("../conformance/cases.json", __dir__)))

  # Stands in for the Google service: tab name => rows, header included.
  let(:tabs) { {} }
  let(:api) { { down: false, deleted: [], appended: [] } }
  let(:service) do
    svc = instance_double(Google::Apis::SheetsV4::SheetsService, :authorization= => nil)
    allow(svc).to receive(:get_spreadsheet) do
      raise IOError, "API down" if api[:down]

      sheets = tabs.keys.each_with_index.map do |title, id|
        Google::Apis::SheetsV4::Sheet.new(properties: Google::Apis::SheetsV4::SheetProperties.new(title: title, sheet_id: id))
      end
      Google::Apis::SheetsV4::Spreadsheet.new(sheets: sheets)
    end
    allow(svc).to receive(:get_spreadsheet_values) { |_, range| Google::Apis::SheetsV4::ValueRange.new(values: tabs[range]) }
    allow(svc).to receive(:batch_update_spreadsheet) do |_, body|
      api[:deleted].concat(body.requests.map { |r| r.delete_dimension.range.start_index })
    end
    allow(svc).to receive(:append_spreadsheet_value) do |_, _, body, **|
      api[:appended].concat(body.values.map(&:first))
    end
    svc
  end

  around do |example|
    names = %w[SKIPPER_ACCESS_TOKEN SKIPPER_CACHE_FILE SKIPPER_CACHE_TTL SKIPPER_FAIL_OPEN SKIPPER_SYNC_ALLOW_DELETE]
    old = names.to_h { |n| [n, ENV[n]] }
    Dir.mktmpdir do |dir|
      ENV.update("SKIPPER_ACCESS_TOKEN" => "token", "SKIPPER_CACHE_FILE" => File.join(dir, "cache.json"),
                 "SKIPPER_CACHE_TTL" => "300")
      example.run
    end
  ensure
    old.each { |n, v| ENV[n] = v }
  end

  before { allow(Google::Apis::SheetsV4::SheetsService).to receive(:new).and_return(service) }

  def config(sheet = "primary", references = [])
    Skipper::Config.new(spreadsheet_id: "sheet-id", credentials: nil, sheet_name: sheet, reference_sheets: references)
  end

  def rows(data) = [%w[testId disabledUntil]] + data

  def iso(time) = time&.utc&.strftime("%Y-%m-%dT%H:%M:%SZ")

  def entries(config) = Skipper::SheetsClient.new(config, writable: false).fetch_all.entries

  cases["normalize"].each do |c|
    it "normalizes #{c['input'].inspect}" do
      expect(Skipper::TestId.normalize(c["input"])).to eq(c["expected"])
    end
  end

  cases["dates"].each do |c|
    it "reads the date cell #{c['cell'].inspect}" do
      tabs["primary"] = rows([["a > t", c["cell"]]])
      expect(iso(entries(config).first.disabled_until)).to eq(c["expected"])
    end
  end

  cases["merge"].each do |c|
    it "merges: #{c['name']}" do
      tabs["primary"] = rows(c["primary"])
      names = c["references"].each_with_index.map { |r, i| "ref#{i}".tap { |n| tabs[n] = rows(r) } }
      got = entries(config("primary", names)).to_h { |e| [Skipper::TestId.normalize(e.test_id), iso(e.disabled_until)] }
      expect(got).to eq(c["expected"])
    end
  end

  cases["fallback"].each do |c|
    it "falls back: #{c['name']}" do
      tabs["primary"] = tabs["other"] = rows([["a > t", "2999-01-01"]])
      ENV["SKIPPER_FAIL_OPEN"] = c["failOpen"].to_s
      unless c["cache"] == "none"
        Skipper::Resolver.new(config(c["cache"] == "other-config" ? "other" : "primary")).initialize!
        if c["cache"] == "expired"
          path = ENV["SKIPPER_CACHE_FILE"]
          File.write(path, JSON.generate(JSON.parse(File.read(path)).merge("ts" => 0)))
        end
      end

      api[:down] = c["fetch"] == "error"
      resolver = Skipper::Resolver.new(config)
      next expect { resolver.initialize! }.to raise_error(IOError, "API down") if c["source"] == "error"

      resolver.initialize!
      expect(resolver.source).to eq(c["source"])
      expect(resolver.enabled?("a > t")).to eq(c["enabled"])
    end
  end

  cases["sync"].each do |c|
    it "syncs: #{c['name']}" do
      tabs["primary"] = rows(c["primary"].map { |id| [id, ""] })
      tabs["reference"] = rows(c["reference"].map { |id| [id, ""] })
      ENV["SKIPPER_SYNC_ALLOW_DELETE"] = c["allowDelete"].to_s
      Skipper::Writer.new(config("primary", ["reference"])).sync(c["discovered"])
      expect(api[:deleted]).to eq(c["deletedRows"])
      expect(api[:appended]).to eq(c["appended"])
    end
  end
end
