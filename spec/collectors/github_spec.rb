# frozen_string_literal: true

require "collectors/github"

RSpec.describe Collectors::GitHub do
  let(:user) { "asonas" }

  def stub_events(events)
    stub_request(:get, %r{\Ahttps://api\.github\.com/users/#{user}/events})
      .to_return(status: 200, headers: { "Content-Type" => "application/json" }, body: JSON.dump(events))
  end

  it "ingests today's PullRequestEvent (opened) and PushEvent" do
    today = "2026-05-15T10:15:00+09:00"
    stub_events([
      {
        "id" => "111",
        "type" => "PullRequestEvent",
        "repo" => { "name" => "asonas/dotfiles" },
        "created_at" => Time.parse(today).utc.iso8601,
        "payload" => {
          "action" => "opened",
          "number" => 42,
          "pull_request" => {
            "title" => "Add activities collector",
            "html_url" => "https://github.com/asonas/dotfiles/pull/42"
          }
        }
      },
      {
        "id" => "112",
        "type" => "PushEvent",
        "repo" => { "name" => "asonas/dotfiles" },
        "created_at" => Time.parse("2026-05-15T16:02:00+09:00").utc.iso8601,
        "payload" => {
          "ref" => "refs/heads/feature/activities",
          "commits" => [{ "sha" => "a" }, { "sha" => "b" }, { "sha" => "c" }]
        }
      }
    ])

    with_tmpdir do |root|
      collector = described_class.new(
        cache_root: root.join("cache"),
        state_root: root.join("state"),
        user: user,
        token: "test-token"
      )
      collector.run(now: Time.parse("2026-05-15T18:00:00+09:00"))

      events = root.join("cache/github/2026-05-15.jsonl").each_line.map { |l| JSON.parse(l) }
      kinds = events.map { |h| h.fetch("kind") }
      expect(kinds).to contain_exactly("pr.opened", "push")
      pr = events.find { |h| h["kind"] == "pr.opened" }
      expect(pr.fetch("attrs").fetch("repo")).to eq("asonas/dotfiles")
      expect(pr.fetch("attrs").fetch("number")).to eq(42)
      expect(pr.fetch("url")).to eq("https://github.com/asonas/dotfiles/pull/42")
    end
  end

  it "ingests today's PullRequestReviewEvent with review state" do
    today = "2026-05-17T11:00:00+09:00"
    stub_events([
      {
        "id" => "300",
        "type" => "PullRequestReviewEvent",
        "repo" => { "name" => "asonas/dotfiles" },
        "created_at" => Time.parse(today).utc.iso8601,
        "payload" => {
          "action" => "created",
          "review" => { "state" => "approved", "body" => "LGTM" },
          "pull_request" => {
            "number" => 99,
            "title" => "Refactor X",
            "html_url" => "https://github.com/asonas/dotfiles/pull/99"
          }
        }
      }
    ])

    with_tmpdir do |root|
      collector = described_class.new(
        cache_root: root.join("cache"),
        state_root: root.join("state"),
        user: user,
        token: "test-token"
      )
      collector.run(now: Time.parse("2026-05-17T18:00:00+09:00"))

      events = root.join("cache/github/2026-05-17.jsonl").each_line.map { |l| JSON.parse(l) }
      expect(events.size).to eq(1)
      e = events.first
      expect(e.fetch("kind")).to eq("pr.reviewed")
      expect(e.fetch("title")).to eq("Refactor X")
      expect(e.fetch("url")).to eq("https://github.com/asonas/dotfiles/pull/99")
      expect(e.fetch("attrs").fetch("repo")).to eq("asonas/dotfiles")
      expect(e.fetch("attrs").fetch("number")).to eq(99)
      expect(e.fetch("attrs").fetch("state")).to eq("approved")
    end
  end

  it "stores last_event_id and skips events at or below the cursor on next run" do
    today_utc = Time.parse("2026-05-15T10:15:00+09:00").utc.iso8601

    with_tmpdir do |root|
      collector = described_class.new(
        cache_root: root.join("cache"),
        state_root: root.join("state"),
        user: user,
        token: "test-token"
      )

      stub_events([
        {
          "id" => "200",
          "type" => "PullRequestEvent",
          "repo" => { "name" => "asonas/foo" },
          "created_at" => today_utc,
          "payload" => {
            "action" => "opened", "number" => 1,
            "pull_request" => { "title" => "x", "html_url" => "u" }
          }
        }
      ])
      collector.run(now: Time.parse("2026-05-15T10:30:00+09:00"))

      # Same id served again — should NOT be re-appended
      collector.run(now: Time.parse("2026-05-15T10:45:00+09:00"))

      lines = root.join("cache/github/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(1)

      state = YAML.safe_load_file(root.join("state/github.yml"))
      expect(state.fetch("last_event_id")).to eq("200")
    end
  end
end
