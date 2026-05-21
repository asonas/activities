# frozen_string_literal: true

require "activities/section_renderers/base"

module Activities
  module SectionRenderers
    class Bluesky < Base
      MAX_BODY_LENGTH = 80

      def render(events)
        return "## Bluesky\n\n_イベントなし_\n" if events.empty?

        lines = ["## Bluesky", ""]
        events.sort_by(&:ts).each do |e|
          lines << format_event(e)
        end
        "#{lines.join("\n")}\n"
      end

      private

      def format_event(event)
        prefix = event.kind == "reply" ? "↩ " : ""
        time = hm(event.ts.getlocal)
        body = format_body(event.attrs["text"].to_s)
        link_suffix = format_links(event.attrs["links"])
        post_link = "[post](#{event.url})"

        parts = ["- #{prefix}#{time} #{body}"]
        parts << link_suffix unless link_suffix.empty?
        parts << post_link
        parts.join(" ")
      end

      def format_body(text)
        flat = text.gsub("\n", " ")
        if flat.length > MAX_BODY_LENGTH
          "#{flat[0, MAX_BODY_LENGTH]}…"
        else
          flat
        end
      end

      def format_links(links)
        Array(links).map { |uri| "[link](#{uri})" }.join(" ")
      end
    end
  end
end
