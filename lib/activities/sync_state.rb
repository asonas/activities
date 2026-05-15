# frozen_string_literal: true

require "yaml"
require "fileutils"

module Activities
  class SyncState
    def initialize(path)
      @path = Pathname.new(path)
    end

    def read
      return {} unless @path.exist?

      YAML.safe_load_file(@path, permitted_classes: [Time]) || {}
    end

    def write(data)
      FileUtils.mkdir_p(@path.dirname)
      tmp = @path.sub_ext(".yml.tmp.#{Process.pid}")
      tmp.write(YAML.dump(data))
      File.rename(tmp, @path)
    end

    def update
      data = read
      yield data
      write(data)
    end
  end
end
