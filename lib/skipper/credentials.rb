require "base64"

module Skipper
  # Each credentials object responds to #resolve and returns the service-account JSON string.
  FileCredentials = Struct.new(:path) do
    def resolve = File.read(path)
  end

  Base64Credentials = Struct.new(:encoded) do
    def resolve = Base64.decode64(encoded)
  end

  # Wraps a Hash with the service-account key fields.
  ServiceAccountCredentials = Struct.new(:info) do
    def resolve = JSON.generate(info)
  end
end
