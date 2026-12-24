module Skipper
  # SKIPPER_STALE_DAYS and SKIPPER_MAX_QUARANTINE_DAYS.
  module Policy
    module_function

    # A positive whole number from the environment, or nil when unset or invalid.
    def days_from_env(name)
      raw = ENV[name].to_s
      return nil if raw.empty?
      return raw.to_i if raw.match?(/\A[0-9]+\z/) && raw.to_i.positive?

      Log.alert("#{name} must be a positive whole number; ignoring #{raw.inspect}.")
      nil
    end

    # entries: normalized id => the instant the test is enabled again (or nil).
    def check_max_quarantine(entries, now = Time.now.utc)
      limit = days_from_env("SKIPPER_MAX_QUARANTINE_DAYS")
      return unless limit

      today = now.to_i / 86_400
      # The stored instant is midnight after the last disabled day.
      too_long = entries.select { |_, v| v && (v.to_i / 86_400) - 1 - today > limit }.keys.sort
      return if too_long.empty?

      message = "#{too_long.size} test(s) disabled for more than #{limit} days " \
                "(SKIPPER_MAX_QUARANTINE_DAYS): #{too_long.join(', ')}"
      raise "[skipper] #{message}" if ENV["SKIPPER_MAX_QUARANTINE_FAIL"] == "true"

      Log.alert(message)
    end
  end
end
