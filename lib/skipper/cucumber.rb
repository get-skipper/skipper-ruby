require "skipper"
require "cucumber"
require "gherkin"

module Skipper
  module CucumberAdapter
    @docs = {}

    # "features/login.feature > Login > [Rule >] Scenario". Outline examples map to one row each, by expanded name.
    def self.test_id(scenario)
      file = scenario.location.file
      feature, rules = doc(file)
      lines = [scenario.location, scenario.parent_locations].flat_map { |l| l.lines.flat_map(&:to_a) }
      rule = lines.filter_map { |l| rules[l] }.first
      TestId.build(file, [feature, rule, scenario.name].compact)
    end

    # [feature name, { scenario line => rule name }], parsed once per file.
    def self.doc(file)
      @docs[file] ||= begin
        gd = Gherkin.from_paths([file], include_gherkin_document: true, include_source: false, include_pickles: false)
                    .filter_map(&:gherkin_document).first
        feature = gd&.feature
        rules = {}
        feature&.children&.each do |c|
          c.rule&.children&.each { |rc| rules[(rc.scenario || rc.background)&.location&.line] = c.rule.name }
        end
        [feature&.name, rules]
      end
    end
  end
end

Before do |scenario|
  msg = Skipper::Session.check(Skipper::CucumberAdapter.test_id(scenario))
  skip_this_scenario(msg) if msg
end

AfterAll { Skipper::Session.finish }
