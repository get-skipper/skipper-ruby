module Skipper
  module Log
    module_function

    def debug? = !ENV["SKIPPER_DEBUG"].to_s.empty?

    def log(msg) = (warn("[skipper] #{msg}") if debug?)

    def warn_(msg) = (warn("[skipper] WARN: #{msg}") if debug?)

    # Always printed: for events that change which tests run.
    def alert(msg) = warn("[skipper] WARN: #{msg}")
  end
end
