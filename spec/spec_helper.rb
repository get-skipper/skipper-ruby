require "skipper"
require "tmpdir"

# Dogfooding: gate this suite through the sheet when CI provides credentials.
require "skipper/rspec" if ENV["SKIPPER_SPREADSHEET_ID"]
