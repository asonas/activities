# frozen_string_literal: true

require "activities/section_renderers/base"

module Activities
  module SectionRenderers
    class Scrapbox < Base
      MAX_SUMMARY_LENGTH = 80

      def render(events)
        return "## Scrapbox\n\n_イベントなし_\n" if events.empty?

        lines = ["## Scrapbox", ""]
        events.sort_by(&:ts).each do |e|
          lines << format_event(e)
        end
        "#{lines.join("\n")}\n"
      end

      private

      def format_event(event)
        time = hm(event.ts.getlocal)
        link = "[#{event.title}](#{event.url})"
        summary = format_summary(event.attrs["summary"].to_s)

        if summary.empty?
          "- #{time} #{link}"
        else
          "- #{time} #{link} — #{summary}"
        end
      end

      def format_summary(text)
        flat = text.gsub(/\s+/, " ").strip
        if flat.length > MAX_SUMMARY_LENGTH
          "#{flat[0, MAX_SUMMARY_LENGTH]}…"
        else
          flat
        end
      end
    end
  end
end
