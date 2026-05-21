# frozen_string_literal: true

require "open3"
require "json"
require "pathname"

module Activities
  class BlueskyRunner
    def initialize(tempest_repo:, handle: nil)
      @tempest_repo = Pathname.new(tempest_repo).expand_path
      @handle = handle
    end

    def feed_me(since:, until_at:, limit: 100)
      # tempest has its own .ruby-version (4.0.3) and Gemfile. Use mise exec
      # to pick up the right Ruby for the tempest cwd, and wrap with
      # Bundler.with_unbundled_env to drop the caller's Bundler env so
      # `bundle exec` reads tempest's Gemfile.
      cmd = ["mise", "exec", "--", "bundle", "exec", "exe/tempest"]
      cmd += ["--user", @handle] if @handle
      cmd += ["feed", "me", "--format=json", "--limit", limit.to_s]
      cmd += ["--since", since.iso8601] if since
      cmd += ["--until", until_at.iso8601] if until_at

      stdout, stderr, status =
        if defined?(Bundler)
          Bundler.with_unbundled_env do
            Open3.capture3(*cmd, chdir: @tempest_repo.to_s)
          end
        else
          Open3.capture3(*cmd, chdir: @tempest_repo.to_s)
        end

      unless status.success?
        raise "tempest exited #{status.exitstatus}: #{stderr.strip}"
      end

      stdout.each_line.filter_map do |line|
        stripped = line.strip
        stripped.empty? ? nil : JSON.parse(stripped)
      end
    end
  end
end
