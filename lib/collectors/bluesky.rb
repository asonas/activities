# frozen_string_literal: true

require "time"
require "collectors/base"
require "activities/bluesky_runner"
require "activities/event"

module Collectors
  class Bluesky < Base
    DEFAULT_BACKFILL_WINDOW_DAYS = 7
    DEFAULT_PAGE_SIZE = 100

    def initialize(cache_root:, state_root:, runner:, backfill_window_days: DEFAULT_BACKFILL_WINDOW_DAYS, page_size: DEFAULT_PAGE_SIZE)
      super(cache_root: cache_root, state_root: state_root)
      @runner = runner
      @backfill_window_days = backfill_window_days
      @page_size = page_size
    end

    def source
      "bluesky"
    end

    def run(now: Time.now)
      since = compute_since(now)
      posts = @runner.feed_me(since: since, until_at: now, limit: @page_size)

      events = posts.filter_map { |p| build_event(p) }
      events = dedupe_against_cache(events)

      append_events(events)

      max_indexed_at = posts.map { |p| p["indexed_at"] }.compact.max
      if max_indexed_at
        state.update do |s|
          existing = s["last_indexed_at"]
          s["last_indexed_at"] = [existing, max_indexed_at].compact.max
        end
      end
    end

    private

    def compute_since(now)
      data = state.read
      last = data["last_indexed_at"]
      return now - (@backfill_window_days * 86400) unless last

      last.is_a?(Time) ? last : Time.iso8601(last.to_s)
    end

    def build_event(post)
      uri = post.fetch("uri")
      ts = Time.iso8601(post.fetch("created_at"))
      kind = post["reply"] ? "reply" : "post"
      handle = post.dig("author", "handle")
      did = post.dig("author", "did")
      rkey = uri.split("/").last

      Activities::Event.new(
        id: "bluesky:post:#{uri}",
        source: source,
        kind: kind,
        ts: ts,
        title: nil,
        url: "https://bsky.app/profile/#{handle}/post/#{rkey}",
        attrs: {
          "uri" => uri,
          "cid" => post["cid"],
          "handle" => handle,
          "did" => did,
          "text" => post["text"],
          "langs" => post["langs"] || [],
          "reply_parent_uri" => post.dig("reply", "parent", "uri"),
          "reply_root_uri" => post.dig("reply", "root", "uri"),
          "links" => extract_links(post["facets"]),
          "embed_kind" => post.dig("embed", "kind"),
          "like_count" => post["like_count"] || 0,
          "repost_count" => post["repost_count"] || 0,
          "reply_count" => post["reply_count"] || 0
        }
      )
    end

    def extract_links(facets)
      Array(facets).filter_map do |f|
        f["uri"] if f["kind"] == "link"
      end
    end

    def dedupe_against_cache(events)
      seen_by_date = events.group_by { |e| e.ts.getlocal.strftime("%Y-%m-%d") }.transform_values do |group|
        path = @cache_root.join(source, "#{group.first.ts.getlocal.strftime('%Y-%m-%d')}.jsonl")
        next [] unless path.exist?

        path.each_line.filter_map do |line|
          stripped = line.strip
          stripped.empty? ? nil : JSON.parse(stripped).fetch("id")
        end
      end

      events.reject do |e|
        date_key = e.ts.getlocal.strftime("%Y-%m-%d")
        seen_by_date.fetch(date_key, []).include?(e.id)
      end
    end
  end
end
