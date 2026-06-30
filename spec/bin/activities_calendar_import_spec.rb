# frozen_string_literal: true

require "open3"
require "json"

RSpec.describe "bin/activities-calendar-import" do
  def run_cli(*args, stdin:, config:)
    bin = File.expand_path("../../bin/activities-calendar-import", __dir__)
    Open3.capture3(
      "mise", "exec", "--", "ruby", bin, *args, "--config", config.to_s,
      stdin_data: stdin
    )
  end

  def write_config(dir)
    config_path = dir.join("config.yml")
    config_path.write(<<~YAML)
      vault_path: "#{dir.join('vault')}"
      code_root: "#{dir}"
    YAML
    config_path
  end

  it "writes a calendar JSONL cache file from stdin events" do
    with_tmpdir do |dir|
      config = write_config(dir)
      events = [
        {
          "id" => "abc123",
          "summary" => "朝会",
          "start" => { "dateTime" => "2026-05-17T10:00:00+09:00" },
          "end" => { "dateTime" => "2026-05-17T10:30:00+09:00" },
          "htmlLink" => "https://calendar.google.com/event?eid=abc123"
        }
      ]

      _stdout, stderr, status = run_cli(
        "--date", "2026-05-17",
        stdin: JSON.dump(events),
        config: config
      )

      expect(status).to be_success, "stderr: #{stderr}"
      jsonl = dir.join(".cache/calendar/2026-05-17.jsonl")
      expect(jsonl).to exist
      lines = jsonl.each_line.map { |l| JSON.parse(l) }
      expect(lines.size).to eq(1)
      e = lines.first
      expect(e.fetch("id")).to eq("calendar:event:abc123")
      expect(e.fetch("source")).to eq("calendar")
      expect(e.fetch("kind")).to eq("event")
      expect(e.fetch("title")).to eq("朝会")
      expect(e.fetch("url")).to eq("https://calendar.google.com/event?eid=abc123")
      expect(e.fetch("ts")).to eq("2026-05-17T10:00:00+09:00")
      expect(e.fetch("attrs").fetch("start")).to eq("2026-05-17T10:00:00+09:00")
      expect(e.fetch("attrs").fetch("end")).to eq("2026-05-17T10:30:00+09:00")
      expect(e.fetch("attrs").fetch("all_day")).to eq(false)
    end
  end

  it "overwrites the existing JSONL (idempotent re-import)" do
    with_tmpdir do |dir|
      config = write_config(dir)
      cache = dir.join(".cache/calendar/2026-05-17.jsonl")
      cache.parent.mkpath
      cache.write(%({"id":"calendar:event:OLD","source":"calendar","kind":"event","ts":"2026-05-17T01:00:00+09:00","title":"Old","url":null,"attrs":{"start":"2026-05-17T01:00:00+09:00","end":null,"all_day":false}}\n))

      events = [{
        "id" => "new",
        "summary" => "New Event",
        "start" => { "dateTime" => "2026-05-17T11:00:00+09:00" },
        "end" => { "dateTime" => "2026-05-17T11:30:00+09:00" }
      }]
      _, stderr, status = run_cli("--date", "2026-05-17", stdin: JSON.dump(events), config: config)
      expect(status).to be_success, "stderr: #{stderr}"

      lines = cache.each_line.map { |l| JSON.parse(l) }
      expect(lines.size).to eq(1)
      expect(lines.first.fetch("id")).to eq("calendar:event:new")
    end
  end

  it "treats events with start.date (no dateTime) as all_day" do
    with_tmpdir do |dir|
      config = write_config(dir)
      events = [{
        "id" => "holiday",
        "summary" => "祝日",
        "start" => { "date" => "2026-05-17" },
        "end" => { "date" => "2026-05-18" }
      }]
      _, stderr, status = run_cli("--date", "2026-05-17", stdin: JSON.dump(events), config: config)
      expect(status).to be_success, "stderr: #{stderr}"

      line = dir.join(".cache/calendar/2026-05-17.jsonl").each_line.first
      e = JSON.parse(line)
      expect(e.fetch("attrs").fetch("all_day")).to eq(true)
      expect(e.fetch("title")).to eq("祝日")
    end
  end

  it "excludes events that the user declined" do
    with_tmpdir do |dir|
      config = write_config(dir)
      events = [
        {
          "id" => "skip",
          "summary" => "断った会議",
          "start" => { "dateTime" => "2026-05-17T10:00:00+09:00" },
          "end" => { "dateTime" => "2026-05-17T10:30:00+09:00" },
          "attendees" => [{ "email" => "user@example.com", "self" => true, "responseStatus" => "declined" }]
        },
        {
          "id" => "keep",
          "summary" => "出る会議",
          "start" => { "dateTime" => "2026-05-17T11:00:00+09:00" },
          "end" => { "dateTime" => "2026-05-17T11:30:00+09:00" },
          "attendees" => [{ "email" => "user@example.com", "self" => true, "responseStatus" => "accepted" }]
        }
      ]
      _, stderr, status = run_cli("--date", "2026-05-17", stdin: JSON.dump(events), config: config)
      expect(status).to be_success, "stderr: #{stderr}"

      lines = dir.join(".cache/calendar/2026-05-17.jsonl").each_line.map { |l| JSON.parse(l) }
      titles = lines.map { |h| h["title"] }
      expect(titles).to contain_exactly("出る会議")
    end
  end

  it "writes an empty JSONL when no events" do
    with_tmpdir do |dir|
      config = write_config(dir)
      _, stderr, status = run_cli("--date", "2026-05-17", stdin: "[]", config: config)
      expect(status).to be_success, "stderr: #{stderr}"

      path = dir.join(".cache/calendar/2026-05-17.jsonl")
      expect(path).to exist
      expect(path.read).to eq("")
    end
  end
end
