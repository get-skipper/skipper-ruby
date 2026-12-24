module Skipper
  # Per-process state shared by the RSpec and Minitest adapters.
  # The process that fetches the sheet owns the run: it exports SKIPPER_WORKER_CACHE_FILE and
  # SKIPPER_DISCOVERED_DIR, so child workers rehydrate instead of re-fetching and report their IDs.
  module Session
    @mutex = Mutex.new
    @discovered = []
    @suppressed = []
    @resolver = nil
    @dir = nil
    @owner = false
    @started = false
    @cache = CacheManager.new

    class << self
      attr_reader :resolver

      # Idempotent; call before the first test. No config => Skipper is off and all tests run.
      def start
        @mutex.synchronize do
          # A failed load fails every test that asks, not only the first one.
          raise @failure if @failure
          next if @started

          @started = true
          if (file = ENV["SKIPPER_WORKER_CACHE_FILE"]) && File.exist?(file)
            @resolver = Resolver.from_marshal(@cache.read_resolver_cache(file))
          elsif (cfg = Skipper.config) && cfg.spreadsheet_id && cfg.credentials
            @resolver = Resolver.new(cfg).initialize!
            @dir = @cache.write_resolver_cache(@resolver.marshal)
            ENV["SKIPPER_WORKER_CACHE_FILE"] = File.join(@dir, CacheManager::CACHE_FILE)
            ENV["SKIPPER_DISCOVERED_DIR"] = @dir
            @owner = true
          end
        rescue StandardError => e
          @failure = e
          raise
        end
      end

      # Records the test and returns a skip message when the sheet disables it, else nil.
      def check(test_id)
        start
        return nil unless @resolver

        @mutex.synchronize { @discovered << test_id }
        return nil if @resolver.enabled?(test_id)

        @mutex.synchronize { @suppressed << test_id }
        until_at = @resolver.disabled_until(test_id)
        "[skipper] Test disabled#{" until #{until_at.strftime('%Y-%m-%d')}" if until_at}"
      end

      # Owner only: emit the report, and in sync mode reconcile the sheet.
      def finish
        unless @owner
          flush_worker_ids
          return
        end
        now = Time.now.utc
        entries = @resolver.entries
        normalized = ->(id) { TestId.normalize(id) }
        re_enabled = @discovered.reject { |id| @suppressed.include?(id) }
                                .select { |id| (u = entries[normalized.(id)]) && u <= now }
        Report.emit(Report.build(entries, @suppressed, re_enabled,
                                 source: @resolver.source, details: @resolver.details))

        if Skipper.sync?
          @cache.write_discovered_ids(@dir, @discovered) unless @discovered.empty?
          Writer.new(Skipper.config).sync(@cache.merge_discovered_ids(@dir))
        end
      ensure
        @cache.cleanup(@dir) if @owner && @dir
        reset
      end

      def reset
        @discovered = []
        @suppressed = []
        @resolver = @dir = @failure = nil
        @owner = @started = false
        ENV.delete("SKIPPER_WORKER_CACHE_FILE")
        ENV.delete("SKIPPER_DISCOVERED_DIR")
      end

      private

      def flush_worker_ids
        dir = ENV["SKIPPER_DISCOVERED_DIR"]
        @cache.write_discovered_ids(dir, @discovered) if dir && !@discovered.empty?
      end
    end
  end
end
