# frozen_string_literal: true

require "activities/event"
require "activities/section_renderers/base"

module Activities
  module SectionRenderers
    class Browser < Base
      MAX_ENTRIES = 20
      FOOTER = "_全件: `data/browser.db`, 検索: `bin/activities-browser-search`_"

      def render(events)
        return "## Browser\n\n_履歴なし_\n" if events.empty?

        aggregated = aggregate(events)
        sorted = aggregated.sort_by { |entry| [-entry[:visit_count], entry[:url]] }
        top = sorted.first(MAX_ENTRIES)

        lines = ["## Browser", ""]
        top.each_with_index do |entry, idx|
          lines << "#{idx + 1}. [#{entry[:title]}](#{entry[:url]}) — #{entry[:visit_count]}回"
        end
        lines << ""
        lines << FOOTER
        "#{lines.join("\n")}\n"
      end

      private

      def aggregate(events)
        by_url = {}
        events.each do |e|
          url = e.url
          entry = by_url[url] ||= { url: url, title: nil, host: nil, visit_count: 0 }
          entry[:title] ||= e.title
          entry[:host] ||= e.attrs["host"]
          entry[:visit_count] += (e.attrs["visit_count"] || 0)
        end
        by_url.each_value do |entry|
          entry[:title] ||= entry[:host] || entry[:url]
        end
        by_url.values
      end
    end
  end
end
