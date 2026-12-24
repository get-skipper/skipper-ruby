# skipper-ruby

Test-gating for Ruby via Google Spreadsheet: enable or disable tests without changing code, by updating a date in a Google Sheet. Works with **RSpec**, **Minitest** and **Cucumber**. Same behavior as the other [Skipper](https://github.com/get-skipper/skipper) ports.

## Install

```ruby
# Gemfile
gem "get-skipper", group: :test
```

## Usage

### RSpec

```ruby
# spec/spec_helper.rb
require "skipper/rspec"

Skipper.configure do |c|
  c.spreadsheet_id = "YOUR_SPREADSHEET_ID"
  c.credentials    = Skipper::FileCredentials.new("./service-account.json")
  c.sheet_name     = "skipper-ruby" # optional: defaults to the first sheet
end
```

### Minitest

```ruby
# test/test_helper.rb
require "skipper/minitest"
# same Skipper.configure block as above
```

### Cucumber

```ruby
# features/support/env.rb
require "skipper/cucumber"
# same Skipper.configure block as above
```

Scenario IDs look like `features/login.feature > Login > works` (with the `Rule` name before the scenario when there is one). Add `cucumber` to your own Gemfile: it is not a dependency of this gem.

Or skip `Skipper.configure` and set env vars: `SKIPPER_SPREADSHEET_ID`, `SKIPPER_SHEET_NAME`, and one of `SKIPPER_CREDENTIALS_FILE`, `GOOGLE_CREDS_B64` or `SKIPPER_ACCESS_TOKEN`.

## How it works

The sheet has a `testId` column and a `disabledUntil` column (`YYYY-MM-DD`). A test whose date is today or in the future (UTC) is skipped; tests not in the sheet, or with a past date, run. Test IDs look like `spec/auth_spec.rb > Login > works` (RSpec: file, then group descriptions, then example description) and `test/auth_test.rb > LoginTest > test_works` (Minitest). Matching is case- and whitespace-insensitive.

At the end of the run a quarantine report goes to `GITHUB_STEP_SUMMARY` (or stdout) and `skipper-report.json`.

### Sync mode

`SKIPPER_MODE=sync` adds newly discovered tests to the sheet. Rows for tests that no longer exist in the files you ran are only deleted when `SKIPPER_SYNC_ALLOW_DELETE=true`. Run sync from a single CI job.

## Quarantine report

`skipper-report.json` includes where the skip list came from (`source`: `api`, `cache` or
`fail-open`), the suppressed tests (`tests`), those that run again from today (`expired_today`) and,
when `SKIPPER_STALE_DAYS` is set, those expired longer than that (`stale`).

Optional spreadsheet columns `owner`, `issue` and `reason` are listed per test; rename them with
`owner_column`, `issue_column` and `reason_column` in `Skipper.configure`.

`SKIPPER_MAX_QUARANTINE_DAYS` warns when a date is further away than that many days; with
`SKIPPER_MAX_QUARANTINE_FAIL=true` loading the sheet fails instead. Both are off by default.

## Credential variables

Every Skipper port and [`doctor`](https://github.com/get-skipper/doctor) use the same names. Some integrations read them on their own; where configuration is written in code, pass these variables to it.

| Variable | Value |
|---|---|
| `SKIPPER_SPREADSHEET_ID` | Spreadsheet ID |
| `SKIPPER_CREDENTIALS_FILE` | Path to the service-account JSON file (local development) |
| `GOOGLE_CREDS_B64` | Base64-encoded service-account JSON (CI secrets) |
| `SKIPPER_ACCESS_TOKEN` | Pre-issued OAuth access token; replaces the service-account key |
| `SKIPPER_SHEET_NAME` | Sheet tab name |

## Environment variables

| Variable | Default | Purpose |
|---|---|---|
| `SKIPPER_MODE` | `read-only` | `sync` to write to the sheet |
| `SKIPPER_DEBUG` | off | Verbose logging |
| `SKIPPER_FAIL_OPEN` | `true` | Run all tests if the sheet is unreachable and no fresh cache exists |
| `SKIPPER_CACHE_FILE` / `SKIPPER_CACHE_TTL` | `.skipper-cache.json` / `300` | API-failure fallback cache |
| `SKIPPER_ACCESS_TOKEN` | – | Pre-issued token (e.g. Workload Identity Federation) instead of a key |

## Limitations

- Parallel runners: the process that fetches the sheet exports `SKIPPER_WORKER_CACHE_FILE` / `SKIPPER_DISCOVERED_DIR`, so child processes it spawns reuse them. Runners that start workers *before* any test process (e.g. `parallel_tests`) make each worker fetch on its own, and sync from workers is not coordinated: run sync serially.
- Parameterized/dynamically generated examples that share a description map to the same row.

## Development

```sh
bundle install
bundle exec rspec
```
