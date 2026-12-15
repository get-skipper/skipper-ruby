require "skipper"
require "rspec/core"

module Skipper
  module RSpecAdapter
    # "spec/auth_spec.rb > Login > works". Parameterized/shared examples map to one row by title.
    def self.test_id(example)
      group_titles = example.example_group.parent_groups.reverse.map(&:description)
      TestId.build(example.metadata[:absolute_file_path] || example.file_path, group_titles + [example.description])
    end
  end
end

RSpec.configure do |config|
  config.before(:suite) { Skipper::Session.start }

  config.before(:each) do |example|
    msg = Skipper::Session.check(Skipper::RSpecAdapter.test_id(example))
    skip(msg) if msg
  end

  config.after(:suite) { Skipper::Session.finish }
end
