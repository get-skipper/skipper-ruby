require "minitest/autorun"
require "skipper/minitest"

class LoginTest < Minitest::Test
  def test_runs = assert(true)
  def test_is_quarantined = raise("must be skipped")
end
