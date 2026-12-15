require "open3"
require "json"

# Runs the fixtures in a subprocess with a pre-built resolver cache: no network needed.
RSpec.describe "adapters" do
  def run_with_cache(ids, *cmd)
    Dir.mktmpdir do |dir|
      cache = File.join(dir, "cache.json")
      File.write(cache, JSON.generate(ids.to_h { |id| [id, (Time.now.utc + 3600).iso8601] }))
      env = { "SKIPPER_WORKER_CACHE_FILE" => cache, "SKIPPER_DISCOVERED_DIR" => dir }
      Open3.capture2e(env, *cmd, chdir: Dir.pwd).first
    end
  end

  it "RSpec skips a disabled example and runs the rest" do
    out = run_with_cache(["spec/fixtures/gated_fixture.rb > login > is quarantined"],
                         "bundle", "exec", "ruby", "-Ilib", "-S", "rspec", "--no-color", "spec/fixtures/gated_fixture.rb")
    expect(out).to match(/2 examples, 0 failures, 1 pending/)
    expect(out).to include("[skipper] Test disabled until")
  end

  it "Minitest skips a disabled test and runs the rest" do
    out = run_with_cache(["test/fixtures/gated_fixture.rb > logintest > test_is_quarantined"],
                         "bundle", "exec", "ruby", "-Ilib", "test/fixtures/gated_fixture.rb")
    expect(out).to match(/2 runs, 1 assertions, 0 failures, 0 errors, 1 skips/)
  end

  it "Cucumber skips a disabled scenario and runs the rest" do
    out = run_with_cache(["spec/fixtures/cucumber/gated.feature > login > is quarantined"],
                         "bundle", "exec", "ruby", "-Ilib", "-S", "cucumber", "--no-color",
                         "--require", "spec/fixtures/cucumber", "spec/fixtures/cucumber/gated.feature")
    expect(out).to match(/2 scenarios \(1 skipped, 1 passed\)/)
  end
end
