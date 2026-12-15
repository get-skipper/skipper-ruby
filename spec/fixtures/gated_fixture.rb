require "skipper/rspec"

RSpec.describe "Login" do
  it("runs") { expect(1).to eq(1) }
  it("is quarantined") { raise "must be skipped" }
end
