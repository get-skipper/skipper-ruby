module Skipper
  # Mode is the string "sync" or "read-only" (default).
  def self.mode = ENV["SKIPPER_MODE"] == "sync" ? "sync" : "read-only"

  def self.sync? = mode == "sync"
end
