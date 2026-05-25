# frozen_string_literal: true

require "json"
require "net/http"
require "time"
require "uri"
require "collectors/base"
require "activities/event"

module Collectors
  class Scrapbox < Base
    DEFAULT_BACKFILL_WINDOW_DAYS = 7
    DEFAULT_PAGE_SIZE = 100
    API_BASE = "https://scrapbox.io/api/pages"

    def initialize(cache_root:, state_root:, project:, backfill_window_days: DEFAULT_BACKFILL_WINDOW_DAYS, page_size: DEFAULT_PAGE_SIZE)
      super(cache_root: cache_root, state_root: state_root)
      @project = project
      @backfill_window_days = backfill_window_days
      @page_size = page_size
    end

    def source
      "scrapbox"
    end

    def run(now: Time.now)
      since = compute_since(now)
      pages = fetch_pages

      events = pages.filter_map { |page| build_event(page, since) }
      append_events(events)

      max_updated = pages.map { |p| p["updated"] }.compact.max
      return unless max_updated

      max_time = Time.at(max_updated)
      state.update do |s|
        existing = s["last_updated"]
        s["last_updated"] = if existing
                              [Time.iso8601(existing.to_s), max_time].max.iso8601
                            else
                              max_time.iso8601
                            end
      end
    end

    private

    def compute_since(now)
      data = state.read
      last = data["last_updated"]
      return now - (@backfill_window_days * 86400) unless last

      last.is_a?(Time) ? last : Time.iso8601(last.to_s)
    end

    def fetch_pages
      uri = URI("#{API_BASE}/#{URI.encode_www_form_component(@project)}?limit=#{@page_size}&sort=updated")
      res = Net::HTTP.start(uri.host, uri.port, use_ssl: true) do |http|
        http.request(Net::HTTP::Get.new(uri.request_uri, "User-Agent" => "claude-code/1.0"))
      end
      raise "Scrapbox API #{res.code}: #{res.body}" unless res.code == "200"

      JSON.parse(res.body).fetch("pages", [])
    end

    def build_event(page, since)
      updated = page["updated"]
      return nil unless updated

      ts = Time.at(updated)
      return nil if ts < since

      title = page.fetch("title")
      summary = extract_summary(page["descriptions"])

      Activities::Event.new(
        id: "scrapbox:page:#{page.fetch('id')}",
        source: "scrapbox",
        kind: "update",
        ts: ts,
        title: title,
        url: "https://scrapbox.io/#{@project}/#{URI.encode_www_form_component(title)}",
        attrs: {
          "summary" => summary,
          "lines_count" => page["linesCount"],
          "chars_count" => page["charsCount"],
          "project" => @project,
          "created" => page["created"] && Time.at(page["created"]).iso8601,
          "pinned" => (page["pin"] || 0).positive?
        }
      )
    end

    def extract_summary(descriptions)
      Array(descriptions)
        .reject { |line| line.to_s.match?(/\A\[.*\]\z/) }
        .map { |line| line.to_s.strip }
        .reject(&:empty?)
        .first(2)
        .join(" ")
    end
  end
end
