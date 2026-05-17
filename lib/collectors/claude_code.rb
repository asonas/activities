# frozen_string_literal: true

require "json"
require "set"
require "collectors/base"

module Collectors
  class ClaudeCode < Base
    def initialize(cache_root:, state_root:, claude_projects_root: Pathname.new(File.expand_path("~/.claude/projects")))
      super(cache_root: cache_root, state_root: state_root)
      @claude_projects_root = Pathname.new(claude_projects_root)
    end

    def source
      "claude_code"
    end

    def run(now: Time.now)
      today = now.getlocal.strftime("%Y-%m-%d")
      seen_ids = load_seen_ids(today)
      new_events = []

      Dir.glob(@claude_projects_root.join("*/sessions-index.json")).each do |index_path|
        index = JSON.parse(File.read(index_path))
        Array(index["entries"]).each do |entry|
          next if entry["isSidechain"]
          next unless Time.iso8601(entry.fetch("created")).getlocal.strftime("%Y-%m-%d") == today

          id = "claude_code:session:#{entry.fetch('sessionId')}"
          next if seen_ids.include?(id)

          new_events << Activities::Event.new(
            id: id,
            source: source,
            kind: "session",
            ts: Time.iso8601(entry.fetch("created")),
            title: entry["firstPrompt"]&.then { |s| s[0, 80] },
            url: nil,
            attrs: {
              "session_id" => entry.fetch("sessionId"),
              "project_path" => entry.fetch("projectPath"),
              "started_at" => entry.fetch("created"),
              "ended_at" => entry.fetch("modified"),
              "message_count" => entry.fetch("messageCount")
            }
          )
        end
      end

      append_events(new_events)
      state.update { |s| s["last_run_at"] = now.iso8601 }
    end

    private

    def load_seen_ids(today)
      path = @cache_root.join(source, "#{today}.jsonl")
      return Set.new unless path.exist?

      ids = Set.new
      File.foreach(path) do |line|
        next if line.strip.empty?

        h = JSON.parse(line)
        ids << h["id"]
      end
      ids
    end
  end
end
