require "spec_helper"

RSpec.describe "quarantine policy" do
  # The instant a test disabled through today + days runs again.
  def enabled_at(days) = Time.at(((Time.now.to_i / 86_400) + days + 1) * 86_400).utc

  def with_env(vars)
    old = vars.keys.to_h { |k| [k, ENV[k]] }
    vars.each { |k, v| ENV[k] = v }
    yield
  ensure
    old.each { |k, v| ENV[k] = v }
  end

  it "reports source, columns, expired today and stale" do
    entries = { "a" => enabled_at(2), "today" => enabled_at(-1), "old" => enabled_at(-40) }
    with_env("SKIPPER_STALE_DAYS" => "30") do
      report = Skipper::Report.build(entries, [], [], source: "cache", details: { "a" => { "owner" => "ann" } })
      expect(report["tests"]).to eq([{ "test_id" => "a", "disabled_until" => (enabled_at(2) - 86_400).strftime("%Y-%m-%d"),
                                       "owner" => "ann" }])
      expect(report["expired_today"]).to eq(["today"])
      expect(report["stale"]).to eq(["old"])
      expect(Skipper::Report.markdown(report)).to include("⚠️ Skip list source: `cache`")
    end
  end

  it "warns, or raises when asked, beyond the limit" do
    entries = { "ok" => enabled_at(10), "long" => enabled_at(11), "none" => nil }
    with_env("SKIPPER_MAX_QUARANTINE_DAYS" => "10", "SKIPPER_MAX_QUARANTINE_FAIL" => nil) do
      expect { Skipper::Policy.check_max_quarantine(entries) }.to output(/: long$/).to_stderr
      ENV["SKIPPER_MAX_QUARANTINE_FAIL"] = "true"
      expect { Skipper::Policy.check_max_quarantine(entries) }.to raise_error(RuntimeError, /: long$/)
    end
  end
end
