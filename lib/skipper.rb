require "json"
require "set"
require_relative "skipper/version"
require_relative "skipper/mode"
require_relative "skipper/logger"
require_relative "skipper/credentials"
require_relative "skipper/config"
require_relative "skipper/testid"
require_relative "skipper/cache"
require_relative "skipper/client"
require_relative "skipper/policy"
require_relative "skipper/resolver"
require_relative "skipper/report"
require_relative "skipper/writer"
require_relative "skipper/session"

module Skipper
  class << self
    attr_writer :config

    # Call from spec_helper.rb / test_helper.rb.
    def configure
      yield(self.config = Config.new(spreadsheet_id: nil, credentials: nil))
    end

    def config = @config || config_from_env
  end
end
