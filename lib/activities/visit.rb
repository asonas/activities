# frozen_string_literal: true

require "time"

module Activities
  # Value object representing one visit to a URL in a browser's history.
  #
  # - browser: one of "safari", "chrome", "firefox"
  # - url, title: from the browser's history record
  # - visited_at: Ruby Time (already normalized from browser-specific epoch)
  # - visit_count: Integer
  # - source_id: String identifier unique within (browser); used for UPSERT
  Visit = Data.define(:browser, :url, :title, :visited_at, :visit_count, :source_id)
end
