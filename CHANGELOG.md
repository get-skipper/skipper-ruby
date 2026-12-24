# Changelog

## 0.3.0 - 2026-12-24

- Sync no longer appends to the primary sheet a test ID that is already listed in a reference sheet.
- The report shows where the skip list came from (`source`), lists suppressed tests with the optional `owner`, `issue` and `reason` columns, and adds `expired_today` and `stale` (`SKIPPER_STALE_DAYS`).
- `SKIPPER_MAX_QUARANTINE_DAYS` / `SKIPPER_MAX_QUARANTINE_FAIL` limit how long a test can be quarantined.
- When loading the sheet fails, every test now fails, not only the first one (Minitest and Cucumber used to run the rest ungated).

## 0.2.1 - 2026-12-23

- CI only: updated GitHub Actions. No library changes.

## 0.2.0 - 2026-12-15

- Cucumber adapter: `require "skipper/cucumber"`.
- A missing sheet tab now raises a clear error listing the available tabs, instead of Google's bare 400.

## 0.1.0 - 2026-12-15

- Initial Ruby port: core (Sheets client, resolver, cache, report, writer) plus RSpec and Minitest adapters.
