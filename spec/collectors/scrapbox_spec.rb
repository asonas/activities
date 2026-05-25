# frozen_string_literal: true

require "collectors/scrapbox"

RSpec.describe Collectors::Scrapbox do
  let(:project) { "asonas-memo" }
  let(:api_url) { "https://scrapbox.io/api/pages/#{project}?limit=100&sort=updated" }

  def build_collector(cache_root, state_root, **opts)
    described_class.new(
      cache_root: cache_root,
      state_root: state_root,
      project: project,
      **opts
    )
  end

  def stub_pages(pages)
    body = JSON.dump({
      "projectName" => project,
      "skip" => 0,
      "limit" => 100,
      "count" => pages.size,
      "pages" => pages
    })
    stub_request(:get, api_url).to_return(status: 200, body: body, headers: { "Content-Type" => "application/json" })
  end

  it "fetches pages and writes events grouped by JST date of updated timestamp" do
    with_tmpdir do |root|
      recent = {
        "id" => "p222",
        "title" => "2026-05-25",
        "descriptions" => ["[月曜日]", "国会議事堂の見学会にお呼ばれした"],
        "pin" => 0,
        "created" => Time.parse("2026-05-25T13:30:00+09:00").to_i,
        "updated" => Time.parse("2026-05-25T14:00:00+09:00").to_i,
        "linesCount" => 20,
        "charsCount" => 500
      }
      stub_pages([recent])

      collector = build_collector(root.join("cache"), root.join("state"))
      collector.run(now: Time.parse("2026-05-25T20:00:00+09:00"))

      jsonl = root.join("cache/scrapbox/2026-05-25.jsonl")
      expect(jsonl).to exist
      events = jsonl.each_line.map { |l| JSON.parse(l) }
      expect(events.size).to eq(1)
      e = events.first
      expect(e.fetch("source")).to eq("scrapbox")
      expect(e.fetch("kind")).to eq("update")
      expect(e.fetch("id")).to eq("scrapbox:page:p222")
      expect(e.fetch("title")).to eq("2026-05-25")
      expect(e.fetch("url")).to eq("https://scrapbox.io/asonas-memo/2026-05-25")
      expect(e.dig("attrs", "summary")).to include("国会議事堂")
      expect(e.dig("attrs", "project")).to eq("asonas-memo")
      expect(e.dig("attrs", "lines_count")).to eq(20)
    end
  end

  it "URL-encodes titles with spaces and non-ASCII characters" do
    with_tmpdir do |root|
      stub_pages([{
        "id" => "p1",
        "title" => "今日のメモ",
        "descriptions" => ["内容"],
        "pin" => 0,
        "created" => Time.parse("2026-05-25T10:00:00+09:00").to_i,
        "updated" => Time.parse("2026-05-25T10:00:00+09:00").to_i,
        "linesCount" => 3,
        "charsCount" => 50
      }])

      collector = build_collector(root.join("cache"), root.join("state"))
      collector.run(now: Time.parse("2026-05-25T20:00:00+09:00"))

      e = root.join("cache/scrapbox/2026-05-25.jsonl").each_line.map { |l| JSON.parse(l) }.first
      expect(e.fetch("url")).to eq("https://scrapbox.io/asonas-memo/%E4%BB%8A%E6%97%A5%E3%81%AE%E3%83%A1%E3%83%A2")
    end
  end

  it "filters out pages whose updated is older than since cursor" do
    with_tmpdir do |root|
      state_dir = root.join("state")
      state_dir.mkpath
      state_dir.join("scrapbox.yml").write({ "last_updated" => Time.parse("2026-05-24T20:00:00+09:00").iso8601 }.to_yaml)

      old_page = {
        "id" => "old",
        "title" => "stale",
        "descriptions" => ["..."],
        "pin" => 0,
        "created" => Time.parse("2026-05-20T00:00:00+09:00").to_i,
        "updated" => Time.parse("2026-05-20T00:00:00+09:00").to_i,
        "linesCount" => 1,
        "charsCount" => 10
      }
      new_page = {
        "id" => "new",
        "title" => "fresh",
        "descriptions" => ["..."],
        "pin" => 0,
        "created" => Time.parse("2026-05-25T10:00:00+09:00").to_i,
        "updated" => Time.parse("2026-05-25T10:00:00+09:00").to_i,
        "linesCount" => 1,
        "charsCount" => 10
      }
      stub_pages([old_page, new_page])

      collector = build_collector(root.join("cache"), state_dir)
      collector.run(now: Time.parse("2026-05-25T20:00:00+09:00"))

      events = root.join("cache/scrapbox/2026-05-25.jsonl").each_line.map { |l| JSON.parse(l) }
      ids = events.map { |e| e.fetch("id") }
      expect(ids).to contain_exactly("scrapbox:page:new")
    end
  end

  it "skips pinned pages whose updated is older than since cursor" do
    with_tmpdir do |root|
      state_dir = root.join("state")
      state_dir.mkpath
      state_dir.join("scrapbox.yml").write({ "last_updated" => Time.parse("2026-05-24T20:00:00+09:00").iso8601 }.to_yaml)

      pinned_old = {
        "id" => "pinned",
        "title" => "pinned-stale",
        "descriptions" => ["..."],
        "pin" => 9007197612354742,
        "created" => Time.parse("2020-01-01T00:00:00+09:00").to_i,
        "updated" => Time.parse("2022-01-01T00:00:00+09:00").to_i,
        "linesCount" => 1,
        "charsCount" => 10
      }
      stub_pages([pinned_old])

      collector = build_collector(root.join("cache"), state_dir)
      collector.run(now: Time.parse("2026-05-25T20:00:00+09:00"))

      expect(root.join("cache/scrapbox/2026-05-25.jsonl")).not_to exist
    end
  end

  it "stores the max updated timestamp into state after a run" do
    with_tmpdir do |root|
      newest = Time.parse("2026-05-25T14:00:00+09:00")
      stub_pages([{
        "id" => "p1",
        "title" => "a",
        "descriptions" => ["x"],
        "pin" => 0,
        "created" => newest.to_i - 3600,
        "updated" => newest.to_i,
        "linesCount" => 1,
        "charsCount" => 10
      }])

      collector = build_collector(root.join("cache"), root.join("state"))
      collector.run(now: Time.parse("2026-05-25T20:00:00+09:00"))

      state = YAML.safe_load_file(root.join("state/scrapbox.yml"))
      expect(state["last_updated"]).to eq(newest.iso8601)
    end
  end

  it "defaults to now - backfill_window_days for since when state is empty" do
    with_tmpdir do |root|
      now = Time.parse("2026-05-25T20:00:00+09:00")
      one_year_ago = now - (365 * 86400)
      stub_pages([{
        "id" => "p1",
        "title" => "old-but-in-window",
        "descriptions" => ["x"],
        "pin" => 0,
        "created" => (one_year_ago + 3600).to_i,
        "updated" => (one_year_ago + 3600).to_i,
        "linesCount" => 1,
        "charsCount" => 10
      }])

      collector = build_collector(root.join("cache"), root.join("state"), backfill_window_days: 365)
      collector.run(now: now)

      jsonl = Dir[root.join("cache/scrapbox/*.jsonl").to_s].first
      expect(jsonl).not_to be_nil
    end
  end
end
