require "json"
require "time"

module Skipper
  # Fetches the spreadsheet once and answers "should this test run?".
  class Resolver
    DEFAULT_API_CACHE_FILE = ".skipper-cache.json".freeze
    DEFAULT_CACHE_TTL = 300

    def initialize(config = nil, entries: {})
      @config = config
      @cache = entries # normalized id => Time or nil
    end

    # Fetches the sheet. On API failure falls back to SKIPPER_CACHE_FILE if fresher than
    # SKIPPER_CACHE_TTL seconds; else, with SKIPPER_FAIL_OPEN (default true), all tests run.
    def initialize!
      path = ENV.fetch("SKIPPER_CACHE_FILE", DEFAULT_API_CACHE_FILE)
      ttl = Integer(ENV.fetch("SKIPPER_CACHE_TTL", DEFAULT_CACHE_TTL.to_s))
      fail_open = ENV.fetch("SKIPPER_FAIL_OPEN", "true").downcase != "false"
      begin
        result = SheetsClient.new(@config).fetch_all
        result.entries.each { |e| @cache[TestId.normalize(e.test_id)] = e.disabled_until }
        Log.log("loaded #{@cache.size} test entries from spreadsheet")
        write_api_cache(path)
      rescue StandardError => e
        cached = read_api_cache(path, ttl)
        if cached
          Log.warn_("API failed (#{e.message}), using cache (#{(Time.now.to_f - cached[:ts]).round}s old)")
          @cache = cached[:entries]
        elsif fail_open
          Log.warn_("API failed (#{e.message}), no valid cache — running all tests (fail-open)")
        else
          raise
        end
      end
      self
    end

    # Tests not in the sheet, with no date, or with a past date run.
    def enabled?(test_id)
      until_at = @cache[TestId.normalize(test_id)]
      until_at.nil? || until_at <= Time.now.utc
    end

    def disabled_until(test_id) = @cache[TestId.normalize(test_id)]

    def entries = @cache.dup

    def marshal = JSON.generate(@cache.transform_values { |v| v&.iso8601 })

    def self.from_marshal(data)
      new(entries: JSON.parse(data).transform_values { |v| v && Time.parse(v).utc })
    end

    private

    def write_api_cache(path)
      payload = { key: cache_key, ts: Time.now.to_f, entries: @cache.transform_values { |v| v&.iso8601 } }
      File.write(path, JSON.generate(payload))
    rescue StandardError => e
      Log.warn_("could not write API cache to #{path.inspect}: #{e.message}")
    end

    def read_api_cache(path, ttl)
      raw = JSON.parse(File.read(path))
      return nil if raw["key"] != cache_key || Time.now.to_f - raw["ts"].to_f > ttl

      { ts: raw["ts"].to_f, entries: raw["entries"].transform_values { |v| v && Time.parse(v).utc } }
    rescue StandardError
      nil
    end

    # Identifies the configuration a cache file belongs to.
    def cache_key = JSON.generate([@config.spreadsheet_id, @config.sheet_name, @config.reference_sheets])
  end
end
