# frozen_string_literal: true

require "collectors/bluesky"

RSpec.describe Collectors::Bluesky do
  let(:fixture_path) { Pathname.new(__dir__).join("../fixtures/bluesky/feed_me.jsonl") }
  let(:fixture_posts) { fixture_path.each_line.map { |l| JSON.parse(l) } }

  let(:runner) { instance_double(Activities::BlueskyRunner) }

  def build_collector(cache_root, state_root, backfill_window_days: 7)
    described_class.new(
      cache_root: cache_root,
      state_root: state_root,
      runner: runner,
      backfill_window_days: backfill_window_days
    )
  end

  it "uses now - backfill_window_days as since when state is empty" do
    with_tmpdir do |root|
      now = Time.parse("2026-05-20T20:00:00+09:00")
      expect(runner).to receive(:feed_me)
        .with(since: now - (7 * 86400), until_at: now, limit: 100)
        .and_return([])
      collector = build_collector(root.join("cache"), root.join("state"))
      collector.run(now: now)
    end
  end

  it "uses last_indexed_at as since when state is populated" do
    with_tmpdir do |root|
      state_dir = root.join("state")
      state_dir.mkpath
      state_dir.join("bluesky.yml").write({ "last_indexed_at" => "2026-05-19T20:00:00Z" }.to_yaml)
      now = Time.parse("2026-05-20T20:00:00+09:00")
      expect(runner).to receive(:feed_me)
        .with(since: Time.iso8601("2026-05-19T20:00:00Z"), until_at: now, limit: 100)
        .and_return([])
      collector = build_collector(root.join("cache"), state_dir)
      collector.run(now: now)
    end
  end

  it "writes events grouped by JST date with kind=post/reply" do
    with_tmpdir do |root|
      allow(runner).to receive(:feed_me).and_return(fixture_posts)
      collector = build_collector(root.join("cache"), root.join("state"))
      collector.run(now: Time.parse("2026-05-20T20:00:00+09:00"))

      events_0520 = root.join("cache/bluesky/2026-05-20.jsonl").each_line.map { |l| JSON.parse(l) }
      kinds_0520 = events_0520.map { |e| e.fetch("kind") }
      expect(kinds_0520).to contain_exactly("post", "post", "reply")

      events_0520.each do |e|
        expect(e.fetch("source")).to eq("bluesky")
        expect(e.fetch("id")).to start_with("bluesky:post:at://")
      end

      events_0520_date = events_0520.find { |e| e.fetch("kind") == "post" }
      expect(events_0520_date.dig("attrs", "handle")).to eq("ason.as")
      expect(events_0520_date.dig("attrs", "text")).to eq("パトレイバーの読み切りよかった")
      expect(events_0520_date.dig("attrs", "links")).to eq(["https://example.com/patlabor"])
      expect(events_0520_date.dig("attrs", "embed_kind")).to eq("external")

      reply = events_0520.find { |e| e.fetch("kind") == "reply" }
      expect(reply.dig("attrs", "reply_parent_uri")).to eq("at://did:plc:other/app.bsky.feed.post/parent")
      expect(reply.dig("attrs", "reply_root_uri")).to eq("at://did:plc:other/app.bsky.feed.post/root")

      events_0520_jst_boundary = root.join("cache/bluesky/2026-05-20.jsonl").each_line.to_a
      # 2026-05-19T15:30:00Z = 2026-05-20T00:30:00+09:00 → goes to 5/20
      expect(events_0520_jst_boundary.size).to eq(3)
    end
  end

  it "stores max indexed_at into state after run" do
    with_tmpdir do |root|
      allow(runner).to receive(:feed_me).and_return(fixture_posts)
      collector = build_collector(root.join("cache"), root.join("state"))
      collector.run(now: Time.parse("2026-05-20T20:00:00+09:00"))

      state = YAML.safe_load_file(root.join("state/bluesky.yml"), permitted_classes: [Time])
      # max indexed_at across fixture is 2026-05-20T01:00:01.000Z
      expect(Time.iso8601(state.fetch("last_indexed_at"))).to eq(Time.iso8601("2026-05-20T01:00:01.000Z"))
    end
  end

  it "deduplicates posts already written to today's cache" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      cache_root.join("bluesky").mkpath
      existing = {
        "id" => "bluesky:post:at://did:plc:nzhcpsryikfegc27zbimbwhq/app.bsky.feed.post/3mmaaaaaaaaaa",
        "source" => "bluesky",
        "kind" => "post",
        "ts" => "2026-05-20T00:30:25+00:00",
        "title" => nil,
        "url" => "https://bsky.app/profile/ason.as/post/3mmaaaaaaaaaa",
        "attrs" => { "handle" => "ason.as" }
      }
      cache_root.join("bluesky/2026-05-20.jsonl").write("#{JSON.generate(existing)}\n")

      allow(runner).to receive(:feed_me).and_return([fixture_posts.first])
      collector = build_collector(cache_root, root.join("state"))
      collector.run(now: Time.parse("2026-05-20T20:00:00+09:00"))

      events = cache_root.join("bluesky/2026-05-20.jsonl").each_line.map { |l| JSON.parse(l) }
      expect(events.size).to eq(1)
    end
  end

  it "computes bsky.app permalink as url" do
    with_tmpdir do |root|
      allow(runner).to receive(:feed_me).and_return([fixture_posts.first])
      collector = build_collector(root.join("cache"), root.join("state"))
      collector.run(now: Time.parse("2026-05-20T20:00:00+09:00"))

      events = root.join("cache/bluesky/2026-05-20.jsonl").each_line.map { |l| JSON.parse(l) }
      expect(events.first.fetch("url")).to eq("https://bsky.app/profile/ason.as/post/3mmaaaaaaaaaa")
    end
  end
end
