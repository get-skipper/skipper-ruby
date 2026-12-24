require "json"
require "time"

module Skipper
  module Report
    module_function

    # entries: normalized id => Time|nil; suppressed/re_enabled: lists of test IDs for this run.
    def build(entries, suppressed, re_enabled, source: nil, details: {})
      now = Time.now.utc
      active = entries.select { |_, v| v && v > now }
      # Days since a test was enabled again, 0 on the first day.
      ages = entries.select { |_, v| v && v <= now }
                    .transform_values { |v| (now.to_i / 86_400) - (v.to_i / 86_400) }
      stale_days = Policy.days_from_env("SKIPPER_STALE_DAYS")
      tests = active.keys.sort.map do |id|
        last_day = (active[id] - 86_400).utc.strftime("%Y-%m-%d")
        { "test_id" => id, "disabled_until" => last_day }.merge(details.fetch(id, {}))
      end
      {
        "generated_at" => now.iso8601,
        "currently_suppressed" => active.size,
        "suppressed_this_run" => suppressed.sort,
        "expiring_this_week" => active.count { |_, v| v <= now + (7 * 86_400) },
        "re_enabled_this_run" => re_enabled.sort,
        "quarantine_days_debt" => active.sum { |_, v| [((v - now) / 86_400).floor, 0].max },
        "source" => source,
        "tests" => tests,
        "expired_today" => ages.select { |_, age| age.zero? }.keys.sort,
        "stale" => ages.select { |_, age| stale_days && age > stale_days }.keys.sort
      }
    end

    def markdown(r)
      lines = ["## Skipper Quarantine Report\n", "| Metric | Value |", "|--------|-------|",
               "| Currently suppressed | #{r['currently_suppressed']} |",
               "| Suppressed this run | #{r['suppressed_this_run'].size} |",
               "| Expiring this week | #{r['expiring_this_week']} |",
               "| Re-enabled this run | #{r['re_enabled_this_run'].size} |",
               "| Quarantine-days debt | #{r['quarantine_days_debt']} |", ""]
      if r["source"]
        warning = r["source"] == "api" ? "" : "⚠️ "
        lines += ["#{warning}Skip list source: `#{r['source']}`", ""]
      end
      described = r.fetch("tests", []).filter_map do |t|
        extra = t.values_at("owner", "reason", "issue").compact
        "- `#{t['test_id']}` until #{t['disabled_until']} · #{extra.join(' · ')}" unless extra.empty?
      end
      lines += ["### Quarantined", ""] + described + [""] unless described.empty?
      { "Stale" => "stale", "Suppressed this run" => "suppressed_this_run", "Re-enabled this run" => "re_enabled_this_run" }.each do |title, key|
        next if r.fetch(key, []).empty?

        lines += ["### #{title}", ""] + r[key].map { |t| "- `#{t}`" } + [""]
      end
      lines.join("\n")
    end

    # Writes the summary to GITHUB_STEP_SUMMARY (or stdout) and skipper-report.json.
    def emit(report)
      md = markdown(report)
      if ENV["GITHUB_STEP_SUMMARY"] then File.write(ENV["GITHUB_STEP_SUMMARY"], md, mode: "a")
      else puts md
      end
      File.write("skipper-report.json", JSON.pretty_generate(report))
    end
  end
end
