# frozen_string_literal: true

require "json"
require "time"

module Activities
  Event = Data.define(:id, :source, :kind, :ts, :title, :url, :attrs) do
    def initialize(id:, source:, kind:, ts:, title: nil, url: nil, attrs: {})
      super(id: id, source: source, kind: kind, ts: ts, title: title, url: url, attrs: attrs)
    end

    def to_jsonl
      JSON.generate(
        "id" => id,
        "source" => source,
        "kind" => kind,
        "ts" => ts.iso8601,
        "title" => title,
        "url" => url,
        "attrs" => attrs
      )
    end

    def self.from_jsonl(line)
      h = JSON.parse(line)
      new(
        id: h.fetch("id"),
        source: h.fetch("source"),
        kind: h.fetch("kind"),
        ts: Time.iso8601(h.fetch("ts")),
        title: h["title"],
        url: h["url"],
        attrs: h["attrs"] || {}
      )
    end
  end
end
