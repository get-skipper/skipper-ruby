require_relative "lib/skipper/version"

Gem::Specification.new do |s|
  s.name = "get-skipper"
  s.version = Skipper::VERSION
  s.summary = "Test-gating for Ruby via Google Spreadsheet (RSpec, Minitest and Cucumber)"
  s.description = "Enable or disable tests without changing code: update a date in a Google Sheet."
  s.authors = ["Skipper"]
  s.license = "MIT"
  s.homepage = "https://github.com/get-skipper/skipper-ruby"
  s.required_ruby_version = ">= 3.0"
  s.files = Dir["lib/**/*.rb", "README.md", "LICENSE", "CHANGELOG.md"]
  s.require_paths = ["lib"]
  s.add_dependency "google-apis-sheets_v4", ">= 0.30"
  s.add_dependency "googleauth", ">= 1.8"
  s.metadata["rubygems_mfa_required"] = "true"
end
