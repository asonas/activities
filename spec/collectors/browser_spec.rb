# frozen_string_literal: true

require "collectors/browser"
require "activities/browser_db"
require "activities/visit"

RSpec.describe Collectors::Browser do
  class FakeReader
    def initialize(name, visits, raise_with: nil)
      @name = name
      @visits = visits
      @raise_with = raise_with
      @last_since = nil
    end
    attr_reader :last_since
    def read(since:)
      @last_since = since
      raise @raise_with if @raise_with
      @visits
    end
  end

  def build_collector(root, readers:, blocklist: [])
    described_class.new(
      cache_root: root.join("cache"),
      state_root: root.join("state"),
      data_dir: root.join("data"),
      readers: readers,
      blocklist: blocklist
    )
  end

  def make_visit(browser:, url:, title:, visited_at:, source_id:, visit_count: 1)
    Activities::Visit.new(
      browser: browser,
      url: url,
      title: title,
      visited_at: visited_at,
      visit_count: visit_count,
      source_id: source_id
    )
  end

  it "#source returns 'browser'" do
    with_tmpdir do |root|
      collector = build_collector(root, readers: {})
      expect(collector.source).to eq("browser")
    end
  end

  it "appends events to JSONL and upserts visits into BrowserDB" do
    with_tmpdir do |root|
      v1 = make_visit(
        browser: "safari",
        url: "https://www.ruby-lang.org/en/",
        title: "Ruby",
        visited_at: Time.parse("2026-05-15T10:00:00+09:00"),
        source_id: "1"
      )
      v2 = make_visit(
        browser: "safari",
        url: "https://github.com/asonas",
        title: "asonas",
        visited_at: Time.parse("2026-05-15T11:00:00+09:00"),
        source_id: "2"
      )
      reader = FakeReader.new(:safari, [v1, v2])
      collector = build_collector(root, readers: { safari: reader })

      collector.run(now: Time.parse("2026-05-15T12:00:00+09:00"))

      lines = root.join("cache/browser/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(2)
      events = lines.map { |l| JSON.parse(l) }
      ids = events.map { |e| e.fetch("id") }
      expect(ids).to contain_exactly("browser:safari:1", "browser:safari:2")

      db = Activities::BrowserDB.new(root.join("data/browser.db"))
      db.bootstrap!
      results = db.search("ruby-lang")
      expect(results.size).to eq(1)
      expect(results.first.url).to eq("https://www.ruby-lang.org/en/")
      db.close
    end
  end

  it "advances the cursor so a second run with the same reader produces no duplicate events" do
    with_tmpdir do |root|
      v1 = make_visit(
        browser: "safari",
        url: "https://example.org/",
        title: "Example",
        visited_at: Time.parse("2026-05-15T10:00:00+09:00"),
        source_id: "1"
      )
      reader = FakeReader.new(:safari, [v1])
      collector = build_collector(root, readers: { safari: reader })

      collector.run(now: Time.parse("2026-05-15T12:00:00+09:00"))
      first_lines = root.join("cache/browser/2026-05-15.jsonl").each_line.to_a
      expect(first_lines.size).to eq(1)

      # Second run: reader will receive a non-nil since (the previous max visited_at)
      reader2 = FakeReader.new(:safari, [])
      collector2 = build_collector(root, readers: { safari: reader2 })
      collector2.run(now: Time.parse("2026-05-15T13:00:00+09:00"))

      expect(reader2.last_since).to be_a(Time)
      expect(reader2.last_since.iso8601).to eq(Time.parse("2026-05-15T10:00:00+09:00").iso8601)

      lines = root.join("cache/browser/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(1)
    end
  end

  it "blocklist excludes events from JSONL but not from BrowserDB" do
    with_tmpdir do |root|
      blocked = make_visit(
        browser: "safari",
        url: "https://www.example.com/page",
        title: "Example",
        visited_at: Time.parse("2026-05-15T10:00:00+09:00"),
        source_id: "1"
      )
      allowed = make_visit(
        browser: "safari",
        url: "https://www.ruby-lang.org/en/",
        title: "Ruby",
        visited_at: Time.parse("2026-05-15T11:00:00+09:00"),
        source_id: "2"
      )
      reader = FakeReader.new(:safari, [blocked, allowed])
      collector = build_collector(root, readers: { safari: reader }, blocklist: ["example.com"])

      collector.run(now: Time.parse("2026-05-15T12:00:00+09:00"))

      lines = root.join("cache/browser/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(1)
      event = JSON.parse(lines.first)
      expect(event.fetch("url")).to eq("https://www.ruby-lang.org/en/")

      db = Activities::BrowserDB.new(root.join("data/browser.db"))
      db.bootstrap!
      expect(db.search("example").size).to eq(1)
      expect(db.search("ruby-lang").size).to eq(1)
      db.close
    end
  end

  it "captures reader exceptions in state and continues with other readers" do
    with_tmpdir do |root|
      good_visit = make_visit(
        browser: "chrome",
        url: "https://www.ruby-lang.org/en/",
        title: "Ruby",
        visited_at: Time.parse("2026-05-15T10:00:00+09:00"),
        source_id: "1"
      )
      bad_reader = FakeReader.new(:safari, [], raise_with: RuntimeError.new("boom"))
      good_reader = FakeReader.new(:chrome, [good_visit])
      collector = build_collector(root, readers: { safari: bad_reader, chrome: good_reader })

      collector.run(now: Time.parse("2026-05-15T12:00:00+09:00"))

      lines = root.join("cache/browser/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(1)
      event = JSON.parse(lines.first)
      expect(event.fetch("id")).to eq("browser:chrome:1")

      state = YAML.safe_load_file(root.join("state/browser.yml"))
      expect(state.fetch("last_error").fetch("browser")).to eq("safari")
      expect(state.fetch("last_error").fetch("message")).to include("boom")
    end
  end

  it "falls back to URL host as title when Visit has nil title" do
    with_tmpdir do |root|
      v = make_visit(
        browser: "safari",
        url: "https://www.ruby-lang.org/en/",
        title: nil,
        visited_at: Time.parse("2026-05-15T10:00:00+09:00"),
        source_id: "1"
      )
      reader = FakeReader.new(:safari, [v])
      collector = build_collector(root, readers: { safari: reader })

      collector.run(now: Time.parse("2026-05-15T12:00:00+09:00"))

      event = JSON.parse(root.join("cache/browser/2026-05-15.jsonl").each_line.first)
      expect(event.fetch("title")).to eq("www.ruby-lang.org")
    end
  end

  it "writes per-browser last_visit_time keyed by reader name" do
    with_tmpdir do |root|
      v_safari = make_visit(
        browser: "safari",
        url: "https://www.ruby-lang.org/en/",
        title: "Ruby",
        visited_at: Time.parse("2026-05-15T10:00:00+09:00"),
        source_id: "s1"
      )
      v_chrome = make_visit(
        browser: "chrome",
        url: "https://github.com/asonas",
        title: "asonas",
        visited_at: Time.parse("2026-05-15T11:00:00+09:00"),
        source_id: "c1"
      )
      collector = build_collector(
        root,
        readers: {
          safari: FakeReader.new(:safari, [v_safari]),
          chrome: FakeReader.new(:chrome, [v_chrome])
        }
      )

      collector.run(now: Time.parse("2026-05-15T12:00:00+09:00"))

      state = YAML.safe_load_file(root.join("state/browser.yml"))
      last = state.fetch("last_visit_time")
      expect(last.keys).to contain_exactly("safari", "chrome")
      expect(Time.parse(last["safari"]).iso8601).to eq(v_safari.visited_at.iso8601)
      expect(Time.parse(last["chrome"]).iso8601).to eq(v_chrome.visited_at.iso8601)
    end
  end

  it "groups visits by JST date so 2026-05-14 21:30 UTC lands in 2026-05-15.jsonl" do
    with_tmpdir do |root|
      v = make_visit(
        browser: "safari",
        url: "https://www.ruby-lang.org/en/",
        title: "Ruby",
        visited_at: Time.utc(2026, 5, 14, 21, 30, 0),
        source_id: "1"
      )
      reader = FakeReader.new(:safari, [v])
      collector = build_collector(root, readers: { safari: reader })

      collector.run(now: Time.parse("2026-05-15T07:00:00+09:00"))

      expect(root.join("cache/browser/2026-05-15.jsonl")).to exist
      expect(root.join("cache/browser/2026-05-14.jsonl")).not_to exist
    end
  end
end
