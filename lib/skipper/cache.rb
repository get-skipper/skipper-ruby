require "json"
require "tmpdir"
require "securerandom"
require "fileutils"

module Skipper
  # Shares resolver state and discovered test IDs between processes via a temp directory.
  class CacheManager
    CACHE_FILE = "cache.json".freeze

    # Writes the resolver cache; returns the directory (cache file is <dir>/cache.json).
    def write_resolver_cache(data)
      dir = Dir.mktmpdir("skipper-")
      File.write(File.join(dir, CACHE_FILE), data)
      Log.log("wrote resolver cache to #{dir}")
      dir
    end

    def read_resolver_cache(file) = File.read(file)

    def write_discovered_ids(dir, ids)
      name = "#{Process.pid}-#{Process.clock_gettime(Process::CLOCK_REALTIME, :nanosecond)}-#{SecureRandom.hex(4)}.json"
      File.write(File.join(dir, name), JSON.generate(ids))
    end

    # Reads every per-process file, dedupes preserving order.
    def merge_discovered_ids(dir)
      Dir.children(dir).sort.each_with_object([]) do |name, out|
        next if name == CACHE_FILE || File.extname(name) != ".json"

        out.concat(JSON.parse(File.read(File.join(dir, name))))
      rescue StandardError => e
        Log.warn_("cannot read discovered file #{name}: #{e.message}")
      end.uniq
    end

    def cleanup(dir) = FileUtils.rm_rf(dir)
  end
end
