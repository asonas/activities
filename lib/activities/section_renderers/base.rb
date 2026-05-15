# frozen_string_literal: true

module Activities
  module SectionRenderers
    class Base
      def render(events)
        raise NotImplementedError
      end

      private

      def hm(time)
        time.strftime("%H:%M")
      end

      def duration(seconds)
        hours = seconds.to_i / 3600
        minutes = (seconds.to_i % 3600) / 60
        if hours.zero?
          "#{minutes}m"
        elsif minutes.zero?
          "#{hours}h"
        else
          "#{hours}h#{minutes}m"
        end
      end
    end
  end
end
