# frozen_string_literal: true

require "activities/event"
require "activities/renderer"
require "activities/section_renderers/browser"

RSpec.describe Activities::SectionRenderers::Browser do
  def event(id:, url:, title:, visit_count:, engine: "safari", host: nil, ts: Time.parse("2026-05-15T10:00:00+09:00"))
    Activities::Event.new(
      id: id,
      source: "browser",
      kind: "visit",
      ts: ts,
      title: title,
      url: url,
      attrs: { "visit_count" => visit_count, "engine" => engine, "host" => host }
    )
  end

  it "is registered in Activities::Renderer" do
    expect(Activities::Renderer::SECTION_RENDERERS["browser"]).to eq(described_class)
  end

  it "renders an empty section when no events" do
    body = described_class.new.render([])
    expect(body).to eq("## Browser\n\n_履歴なし_\n")
  end

  it "renders distinct URLs sorted by visit_count DESC with the footer" do
    events = [
      event(id: "browser:safari:1", url: "https://a.example.com/", title: "Site A", visit_count: 3, host: "a.example.com"),
      event(id: "browser:safari:2", url: "https://b.example.com/", title: "Site B", visit_count: 12, host: "b.example.com"),
      event(id: "browser:safari:3", url: "https://c.example.com/", title: "Site C", visit_count: 8, host: "c.example.com")
    ]

    body = described_class.new.render(events)
    expect(body).to start_with("## Browser\n\n")
    expect(body).to include("1. [Site B](https://b.example.com/) — 12回\n")
    expect(body).to include("2. [Site C](https://c.example.com/) — 8回\n")
    expect(body).to include("3. [Site A](https://a.example.com/) — 3回\n")
    expect(body).to include("\n\n_全件: `data/browser.db`, 検索: `bin/activities-browser-search`_\n")
  end

  it "aggregates visit_count across browsers when URL matches" do
    events = [
      event(id: "browser:safari:1", url: "https://example.com/", title: "Example", visit_count: 3, engine: "safari", host: "example.com"),
      event(id: "browser:chrome:1", url: "https://example.com/", title: "Example", visit_count: 5, engine: "chrome", host: "example.com")
    ]

    body = described_class.new.render(events)
    expect(body).to include("1. [Example](https://example.com/) — 8回\n")
    expect(body.scan(/^\d+\. /).size).to eq(1)
  end

  it "limits entries to top 20" do
    events = (1..25).map do |i|
      event(
        id: "browser:safari:#{i}",
        url: "https://site#{format('%02d', i)}.example.com/",
        title: "Site #{i}",
        visit_count: i,
        host: "site#{format('%02d', i)}.example.com"
      )
    end

    body = described_class.new.render(events)
    numbered_lines = body.scan(/^\d+\. /)
    expect(numbered_lines.size).to eq(20)
    expect(body).to include("1. [Site 25](https://site25.example.com/) — 25回\n")
    expect(body).to include("20. [Site 6](https://site06.example.com/) — 6回\n")
    expect(body).not_to include("[Site 5]")
    expect(body).not_to include("[Site 1]")
  end

  it "falls back to host when title is nil" do
    events = [
      event(id: "browser:safari:1", url: "https://example.com/page", title: nil, visit_count: 4, host: "example.com")
    ]

    body = described_class.new.render(events)
    expect(body).to include("1. [example.com](https://example.com/page) — 4回\n")
  end

  it "breaks ties by URL ASC" do
    events = [
      event(id: "browser:safari:1", url: "https://b.example.com/", title: "B", visit_count: 5, host: "b.example.com"),
      event(id: "browser:safari:2", url: "https://a.example.com/", title: "A", visit_count: 5, host: "a.example.com")
    ]

    body = described_class.new.render(events)
    a_idx = body.index("[A](https://a.example.com/)")
    b_idx = body.index("[B](https://b.example.com/)")
    expect(a_idx).to be < b_idx
    expect(body).to include("1. [A](https://a.example.com/) — 5回\n")
    expect(body).to include("2. [B](https://b.example.com/) — 5回\n")
  end

  it "ends with a trailing newline" do
    events = [
      event(id: "browser:safari:1", url: "https://example.com/", title: "Example", visit_count: 1, host: "example.com")
    ]

    body = described_class.new.render(events)
    expect(body.end_with?("\n")).to be(true)
  end
end
