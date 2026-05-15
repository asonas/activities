# frozen_string_literal: true

require "fileutils"
require "pathname"
require "time"
require "json"
require "activities/event"
require "activities/sync_state"

module Collectors
  class Base
    def initialize(cache_root:, state_root:)
      @cache_root = Pathname.new(cache_root)
      @state_root = Pathname.new(state_root)
    end

    def source
      raise NotImplementedError
    end

    def run(now: Time.now)
      raise NotImplementedError
    end

    protected

    def state
      @state ||= Activities::SyncState.new(@state_root.join("#{source}.yml"))
    end

    def append_events(events)
      events.group_by { |e| e.ts.getlocal.strftime("%Y-%m-%d") }.each do |date_str, group|
        path = @cache_root.join(source, "#{date_str}.jsonl")
        path.parent.mkpath
        File.open(path, "a") do |f|
          group.each { |e| f.puts(e.to_jsonl) }
        end
      end
    end
  end
end
