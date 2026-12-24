module Skipper
  Config = Struct.new(
    :spreadsheet_id, :credentials, :sheet_name, :reference_sheets,
    :test_id_column, :disabled_until_column, :owner_column, :issue_column, :reason_column,
    keyword_init: true
  ) do
    def initialize(**kw)
      super
      self.reference_sheets ||= []
      # camelCase column names match all other ports.
      self.test_id_column ||= "testId"
      self.disabled_until_column ||= "disabledUntil"
      self.owner_column ||= "owner"
      self.issue_column ||= "issue"
      self.reason_column ||= "reason"
    end
  end

  # Minimal config from environment variables; nil when Skipper is not configured.
  def self.config_from_env
    id = ENV["SKIPPER_SPREADSHEET_ID"]
    return nil if id.to_s.empty?

    creds =
      if ENV["SKIPPER_CREDENTIALS_FILE"] then FileCredentials.new(ENV["SKIPPER_CREDENTIALS_FILE"])
      elsif ENV["GOOGLE_CREDS_B64"] then Base64Credentials.new(ENV["GOOGLE_CREDS_B64"])
      elsif ENV["SKIPPER_ACCESS_TOKEN"] then Base64Credentials.new("") # keyless: never resolved
      end
    return nil unless creds

    name = ENV["SKIPPER_SHEET_NAME"]
    Config.new(spreadsheet_id: id, credentials: creds, sheet_name: (name unless name.to_s.empty?))
  end
end
