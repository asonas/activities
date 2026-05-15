# frozen_string_literal: true

require "time"
require "activities/section_renderers/base"

module Activities
  module SectionRenderers
    class ClaudeCode < Base
      def render(events)
        return "## Claude Code\n\n_セッションなし_\n" if events.empty?

        lines = ["## Claude Code", ""]
        events.sort_by { |e| Time.iso8601(e.attrs.fetch("started_at")) }.each do |e|
          started = Time.iso8601(e.attrs.fetch("started_at"))
          ended = Time.iso8601(e.attrs.fetch("ended_at"))
          project = File.basename(e.attrs.fetch("project_path"))
          turns = e.attrs.fetch("message_count")
          lines << "- #{hm(started)}-#{hm(ended)} [[#{project}]] (#{duration(ended - started)}, #{turns} turns)"
        end
        "#{lines.join("\n")}\n"
      end
    end
  end
end
