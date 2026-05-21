# frozen_string_literal: true

require "activities/event"
require "activities/section_renderers/bluesky"

RSpec.describe Activities::SectionRenderers::Bluesky do
  def post_event(text:, ts:, kind: "post", links: [], handle: "ason.as", rkey: "abc123", reply_parent_uri: nil)
    Activities::Event.new(
      id: "bluesky:post:at://did/app.bsky.feed.post/#{rkey}",
      source: "bluesky",
      kind: kind,
      ts: ts,
      title: nil,
      url: "https://bsky.app/profile/#{handle}/post/#{rkey}",
      attrs: {
        "handle" => handle,
        "text" => text,
        "links" => links,
        "reply_parent_uri" => reply_parent_uri,
        "embed_kind" => nil,
        "like_count" => 0,
        "repost_count" => 0,
        "reply_count" => 0
      }
    )
  end

  it "renders an empty section when no events" do
    body = described_class.new.render([])
    expect(body).to eq("## Bluesky\n\n_イベントなし_\n")
  end

  it "renders timestamp, body, link facet, and post permalink for a normal post" do
    events = [
      post_event(
        text: "パトレイバーの読み切りよかった",
        ts: Time.parse("2026-05-20T09:30:00+09:00"),
        links: ["https://example.com/patlabor"],
        rkey: "3mmaaaaaaaaaa"
      )
    ]

    body = described_class.new.render(events)
    expect(body).to include("## Bluesky")
    expect(body).to include("09:30 パトレイバーの読み切りよかった [link](https://example.com/patlabor) [post](https://bsky.app/profile/ason.as/post/3mmaaaaaaaaaa)")
  end

  it "prepends ↩ for kind=reply" do
    events = [
      post_event(
        text: "返信です",
        ts: Time.parse("2026-05-20T10:00:00+09:00"),
        kind: "reply",
        reply_parent_uri: "at://other/app.bsky.feed.post/parent",
        rkey: "3mmbbbbbbbbbb"
      )
    ]

    body = described_class.new.render(events)
    expect(body).to include("- ↩ 10:00 返信です [post](https://bsky.app/profile/ason.as/post/3mmbbbbbbbbbb)")
  end

  it "truncates body longer than 80 chars with …" do
    long_text = "あ" * 100
    events = [
      post_event(
        text: long_text,
        ts: Time.parse("2026-05-20T10:00:00+09:00")
      )
    ]

    body = described_class.new.render(events)
    truncated = "あ" * 80
    expect(body).to include("#{truncated}…")
    expect(body).not_to include("あ" * 90)
  end

  it "replaces newlines in body with single space" do
    events = [
      post_event(
        text: "line1\nline2\n\nline3",
        ts: Time.parse("2026-05-20T10:00:00+09:00")
      )
    ]

    body = described_class.new.render(events)
    expect(body).to include("line1 line2  line3")
  end

  it "renders multiple link facets in order" do
    events = [
      post_event(
        text: "two links",
        ts: Time.parse("2026-05-20T10:00:00+09:00"),
        links: ["https://a.example", "https://b.example"]
      )
    ]

    body = described_class.new.render(events)
    expect(body).to include("[link](https://a.example) [link](https://b.example)")
  end

  it "sorts events in chronological order (oldest first)" do
    events = [
      post_event(text: "late", ts: Time.parse("2026-05-20T18:00:00+09:00"), rkey: "z"),
      post_event(text: "early", ts: Time.parse("2026-05-20T08:00:00+09:00"), rkey: "a")
    ]

    body = described_class.new.render(events)
    early_idx = body.index("early")
    late_idx = body.index("late")
    expect(early_idx).to be < late_idx
  end
end
