# frozen_string_literal: true

require "time"

module Activities
  # Converts browser-specific timestamp encodings into Ruby Time objects.
  #
  # - Safari uses Cocoa epoch (2001-01-01 UTC) measured in seconds (Float).
  # - Chrome uses WebKit epoch (1601-01-01 UTC) measured in microseconds.
  # - Firefox uses PRTime: Unix epoch but in microseconds.
  #
  # All converters return nil when the input is nil or 0 so callers can treat
  # missing visit_time values uniformly.
  module TimeNormalizer
    COCOA_EPOCH_OFFSET = Time.utc(2001, 1, 1).to_i
    WEBKIT_EPOCH_OFFSET = Time.utc(1601, 1, 1).to_i

    module_function

    def cocoa(seconds)
      return nil if seconds.nil? || seconds == 0

      Time.at(seconds + COCOA_EPOCH_OFFSET).utc
    end

    def webkit(microseconds)
      return nil if microseconds.nil? || microseconds == 0

      seconds = microseconds / 1_000_000.0
      Time.at(seconds + WEBKIT_EPOCH_OFFSET).utc
    end

    def prtime(microseconds)
      return nil if microseconds.nil? || microseconds == 0

      seconds = microseconds / 1_000_000.0
      Time.at(seconds).utc
    end
  end
end
