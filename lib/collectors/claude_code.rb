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

      Dir.glob(@claude_projects_root.join("*", "*.jsonl")).each do |path|
        summary = summarize_session(path)
        next unless summary
        next unless summary[:started_at].getlocal.strftime("%Y-%m-%d") == today

        id = "claude_code:session:#{summary[:session_id]}"
        next if seen_ids.include?(id)

        new_events << Activities::Event.new(
          id: id,
          source: source,
          kind: "session",
          ts: summary[:started_at],
          title: summary[:title]&.then { |s| s[0, 80] },
          url: nil,
          attrs: {
            "session_id" => summary[:session_id],
            "project_path" => summary[:project_path],
            "started_at" => summary[:started_at_raw],
            "ended_at" => summary[:ended_at_raw],
            "message_count" => summary[:message_count]
          }
        )
      end

      append_events(new_events)
      state.update { |s| s["last_run_at"] = now.iso8601 }
    end

    private

    def summarize_session(path)
      session_id = nil
      project_path = nil
      started_at_raw = nil
      ended_at_raw = nil
      message_count = 0
      ai_title = nil
      last_prompt = nil

      File.foreach(path) do |line|
        line = line.strip
        next if line.empty?

        entry = begin
          JSON.parse(line)
        rescue JSON::ParserError
          next
        end

        session_id ||= entry["sessionId"]

        case entry["type"]
        when "ai-title"
          ai_title = entry["aiTitle"]
        when "last-prompt"
          last_prompt = entry["lastPrompt"]
        when "user", "assistant"
          next if entry["isSidechain"]
          ts = entry["timestamp"]
          next unless ts

          started_at_raw ||= ts
          ended_at_raw = ts
          project_path ||= entry["cwd"]
          message_count += 1
        end
      end

      return nil unless session_id && started_at_raw && project_path

      {
        session_id: session_id,
        project_path: project_path,
        started_at: Time.iso8601(started_at_raw),
        started_at_raw: started_at_raw,
        ended_at_raw: ended_at_raw,
        message_count: message_count,
        title: ai_title || last_prompt
      }
    end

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
