require "skipper"
require "minitest"

module Skipper
  module MinitestAdapter
    # "test/auth_test.rb > LoginTest > test_works"
    def before_setup
      super
      file = self.class.instance_method(name).source_location&.first || ""
      msg = Skipper::Session.check(Skipper::TestId.build(file, [self.class.name.to_s, name]))
      skip(msg) if msg
    end
  end
end

Minitest::Test.prepend(Skipper::MinitestAdapter)
Minitest.after_run { Skipper::Session.finish }
