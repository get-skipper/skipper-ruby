require "pathname"

module Skipper
  module TestId
    module_function

    # Lowercase, strip, and collapse whitespace for case-insensitive matching.
    def normalize(id) = id.to_s.strip.downcase.gsub(/\s+/, " ")

    # "spec/auth_spec.rb > Login > works". Absolute paths become relative to the project root.
    def build(file_path, title_parts)
      ([relative(file_path)] + title_parts).join(" > ")
    end

    def relative(file_path)
      path = Pathname.new(file_path.to_s)
      if path.absolute?
        root = project_root(path) || Pathname.new(Dir.pwd)
        path = path.relative_path_from(root) if path.to_s.start_with?(root.to_s)
      end
      path.to_s.tr("\\", "/").sub(%r{\A\./}, "")
    end

    # Outermost directory above the file holding a Gemfile or .git, else nil.
    def project_root(path)
      path.dirname.ascend.select { |d| d.join("Gemfile").exist? || d.join(".git").exist? }.last
    end
  end
end
