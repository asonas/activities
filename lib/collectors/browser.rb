# frozen_string_literal: true

require "uri"
require "time"

require "collectors/base"
require "activities/browser_db"
require "activities/event"

module Collectors
  class Browser < Base
    def initialize(cache_root:, state_root:, data_dir:, readers:, blocklist: [], browser_db: nil)
      super(cache_root: cache_root, state_root: state_root)
      @data_dir = Pathname.new(data_dir)
      @readers = readers
      @blocklist = blocklist || []
      @browser_db = browser_db
    end

    def source
      "browser"
    end

    def run(now: Time.now)
      db = @browser_db || Activities::BrowserDB.new(@data_dir.join("browser.db"))
      db.bootstrap!

      current_state = state.read
      last_visit_time = current_state["last_visit_time"] || {}
      new_last_visit_time = last_visit_time.dup
      events_to_append = []

      @readers.each do |name, reader|
        name_str = name.to_s
        last_iso = last_visit_time[name_str]
        since = last_iso ? Time.iso8601(last_iso.to_s) : nil

        begin
          visits = reader.read(since: since)
        rescue StandardError => e
          state.update do |s|
            s["last_error"] = { "browser" => name_str, "message" => e.message }
          end
          next
        end

        max_visited_at = since
        Array(visits).each do |visit|
          db.upsert(visit)

          unless blocked?(visit.url)
            events_to_append << build_event(visit)
          end

          if max_visited_at.nil? || visit.visited_at > max_visited_at
            max_visited_at = visit.visited_at
          end
        end

        new_last_visit_time[name_str] = max_visited_at.iso8601 if max_visited_at
      end

      append_events(events_to_append)

      state.update do |s|
        s["last_visit_time"] = new_last_visit_time
        s["last_run_at"] = now.iso8601
      end

      nil
    ensure
      db.close if db && !@browser_db
    end

    private

    def build_event(visit)
      host = uri_host(visit.url)
      title = visit.title || host
      Activities::Event.new(
        id: "browser:#{visit.browser}:#{visit.source_id}",
        source: source,
        kind: "visit",
        ts: visit.visited_at,
        title: title,
        url: visit.url,
        attrs: {
          "visit_count" => visit.visit_count,
          "engine" => visit.browser,
          "host" => host
        }
      )
    end

    def uri_host(url)
      URI(url).host.to_s
    rescue URI::InvalidURIError
      ""
    end

    def blocked?(url)
      host = URI(url).host.to_s.downcase
      @blocklist.any? { |b| host.include?(b.to_s.downcase) }
    rescue URI::InvalidURIError
      false
    end
  end
end
