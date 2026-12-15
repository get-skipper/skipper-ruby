require "json"
require "time"

module Skipper
  module Report
    module_function

    # entries: normalized id => Time|nil; suppressed/re_enabled: lists of test IDs for this run.
    def build(entries, suppressed, re_enabled)
      now = Time.now.utc
      active = entries.select { |_, v| v && v > now }
      {
        "generated_at" => now.iso8601,
        "currently_suppressed" => active.size,
        "suppressed_this_run" => suppressed.sort,
        "expiring_this_week" => active.count { |_, v| v <= now + (7 * 86_400) },
        "re_enabled_this_run" => re_enabled.sort,
        "quarantine_days_debt" => active.sum { |_, v| [((v - now) / 86_400).floor, 0].max }
      }
    end

    def markdown(r)
      lines = ["## Skipper Quarantine Report\n", "| Metric | Value |", "|--------|-------|",
               "| Currently suppressed | #{r['currently_suppressed']} |",
               "| Suppressed this run | #{r['suppressed_this_run'].size} |",
               "| Expiring this week | #{r['expiring_this_week']} |",
               "| Re-enabled this run | #{r['re_enabled_this_run'].size} |",
               "| Quarantine-days debt | #{r['quarantine_days_debt']} |", ""]
      { "Suppressed this run" => "suppressed_this_run", "Re-enabled this run" => "re_enabled_this_run" }.each do |title, key|
        next if r[key].empty?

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
