# frozen_string_literal: true

require "time"

module Activities
  module SectionRenderers
    class Calendar
      def render(events)
        return "## カレンダー\n\n_予定なし_\n" if events.empty?

        rows = events.sort_by { |e| e.ts }.map { |e| "| #{time_label(e)} | #{e.title || '(無題)'} |" }
        "## カレンダー\n\n| 時刻 | 予定 |\n|------|------|\n#{rows.join("\n")}\n"
      end

      private

      def time_label(event)
        return "終日" if event.attrs["all_day"]

        start_at = Time.iso8601(event.attrs.fetch("start")).getlocal
        end_iso = event.attrs["end"]
        end_at = end_iso ? Time.iso8601(end_iso).getlocal : nil

        end_at ? "#{start_at.strftime('%H:%M')}-#{end_at.strftime('%H:%M')}" : start_at.strftime("%H:%M")
      end
    end
  end
end
