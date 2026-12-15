RSpec.describe "Skipper core" do
  it "normalizes ids" do
    expect(Skipper::TestId.normalize("  Foo   BAR ")).to eq("foo bar")
  end

  it "builds ids with relative forward-slash paths" do
    expect(Skipper::TestId.build("#{Dir.pwd}/spec/a_spec.rb", %w[A b])).to eq("spec/a_spec.rb > A > b")
  end

  describe "date parsing" do
    it "disables through the whole day (UTC midnight of the next day)" do
      expect(Skipper::SheetsClient.parse_date("2026-12-31")).to eq(Time.utc(2027, 1, 1))
    end

    it "returns nil for blank and raises on bad formats and impossible dates" do
      expect(Skipper::SheetsClient.parse_date(" ")).to be_nil
      expect { Skipper::SheetsClient.parse_date("31/12/2026") }.to raise_error(ArgumentError, /YYYY-MM-DD/)
      expect { Skipper::SheetsClient.parse_date("2026-02-31") }.to raise_error(ArgumentError)
    end
  end

  it "raises a clear error when the sheet tab does not exist" do
    sheet = ->(title) { Struct.new(:properties).new(Struct.new(:title, :sheet_id).new(title, 1)) }
    spreadsheet = Struct.new(:sheets).new([sheet.("a"), sheet.("b")])
    client = Skipper::SheetsClient.new(Skipper::Config.new(spreadsheet_id: "x", credentials: nil), writable: false)
    expect { client.send(:fetch_sheet, nil, "nope", spreadsheet) }
      .to raise_error(ArgumentError, /"nope" not found.*"a", "b"/)
  end

  it "merges keeping the latest date" do
    e = ->(id, d) { Skipper::TestEntry.new(test_id: id, disabled_until: d, notes: "", row: 1) }
    merged = Skipper::SheetsClient.merge_entries([e.("A", Time.utc(2030, 1, 1)), e.("b", nil)],
                                                 [e.("a", Time.utc(2031, 1, 1)), e.("B", Time.utc(2030, 1, 1)), e.("c", nil)])
    expect(merged.map(&:disabled_until)).to eq([Time.utc(2031, 1, 1), Time.utc(2030, 1, 1), nil])
  end

  describe Skipper::Resolver do
    it "gates by date and round-trips through marshal" do
      r = described_class.new(entries: { "a" => Time.now.utc + 3600, "b" => Time.now.utc - 3600, "c" => nil })
      r = described_class.from_marshal(r.marshal)
      expect([r.enabled?("A"), r.enabled?("b"), r.enabled?("c"), r.enabled?("unknown")]).to eq([false, true, true, true])
    end

    it "falls back to a fresh api cache on failure, else fails open" do
      cfg = Skipper::Config.new(spreadsheet_id: "x", credentials: nil)
      Dir.mktmpdir do |d|
        file = File.join(d, "c.json")
        ENV["SKIPPER_CACHE_FILE"] = file
        allow_any_instance_of(Skipper::SheetsClient).to receive(:fetch_all).and_raise("boom")
        expect(described_class.new(cfg).initialize!.enabled?("a")).to be(true) # fail-open
        key = JSON.generate(["x", nil, []])
        File.write(file, JSON.generate(key: key, ts: Time.now.to_f, entries: { "a" => (Time.now.utc + 3600).iso8601 }))
        expect(described_class.new(cfg).initialize!.enabled?("a")).to be(false)
        ENV["SKIPPER_FAIL_OPEN"] = "false"
        File.delete(file)
        expect { described_class.new(cfg).initialize! }.to raise_error("boom")
      ensure
        %w[SKIPPER_CACHE_FILE SKIPPER_FAIL_OPEN].each { |k| ENV.delete(k) }
      end
    end
  end

  it "reports quarantine debt" do
    now = Time.now.utc
    r = Skipper::Report.build({ "a" => now + (3 * 86_400) + 60, "b" => now + (30 * 86_400) + 60, "c" => now - 1, "d" => nil }, ["a"], [])
    expect(r).to include("currently_suppressed" => 2, "expiring_this_week" => 1, "quarantine_days_debt" => 33)
  end

  it "finds stale rows only in owned files; malformed rows always" do
    e = ->(id, row) { Skipper::TestEntry.new(test_id: id, disabled_until: nil, notes: "", row: row) }
    entries = [e.("spec/a_spec.rb > x", 1), e.("spec/a_spec.rb > gone", 2), e.("spec/other_spec.rb > y", 3), e.("junk", 4)]
    rows = Skipper::Writer.stale_rows(entries, Set["spec/a_spec.rb"], Set["a_spec.rb"], Set["spec/a_spec.rb > x"])
    expect(rows).to eq([2, 4])
  end

  it "shares discovered ids between processes" do
    c = Skipper::CacheManager.new
    dir = c.write_resolver_cache("{}")
    c.write_discovered_ids(dir, %w[a b])
    c.write_discovered_ids(dir, %w[b c])
    expect(c.merge_discovered_ids(dir)).to eq(%w[a b c])
    c.cleanup(dir)
    expect(Dir.exist?(dir)).to be(false)
  end
end
