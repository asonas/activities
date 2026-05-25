# frozen_string_literal: true

require "date"
require "time"

module Activities
  class Snapshot
    def initialize(registry:, renderer:)
      @registry = registry
      @renderer = renderer
    end

    def run(sources:, dates:, now: Time.now)
      selected = (sources && !sources.empty?) ? sources : @registry.keys
      selected.each do |name|
        factory = @registry.fetch(name) { raise ArgumentError, "unknown source: #{name}" }
        factory.call.run(now: now)
      end
      dates.uniq.each do |date|
        @renderer.render(date: date, sources: selected, now: now)
      end
    end

    def self.parse_date(value, today: Date.today)
      case value
      when "today" then today
      when "yesterday" then today - 1
      else Date.parse(value)
      end
    end
  end
end
