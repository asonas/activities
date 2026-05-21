# frozen_string_literal: true

require "activities/bluesky_runner"

RSpec.describe Activities::BlueskyRunner do
  let(:tempest_repo) { Pathname.new("/Users/asonas/ghq/github.com/asonas/tempest") }

  describe "#feed_me" do
    it "calls tempest CLI with --format=json and parses each JSONL line" do
      stdout = <<~JSONL
        {"uri":"at://did:plc:foo/app.bsky.feed.post/abc","cid":"c1","author":{"did":"did:plc:foo","handle":"ason.as","display_name":"asonas"},"text":"hello","created_at":"2026-05-20T10:00:00.000Z","indexed_at":"2026-05-20T10:00:01.000Z","langs":["ja"],"reply":null,"facets":[],"embed":{"kind":null},"like_count":0,"repost_count":0,"reply_count":0}
        {"uri":"at://did:plc:foo/app.bsky.feed.post/def","cid":"c2","author":{"did":"did:plc:foo","handle":"ason.as","display_name":"asonas"},"text":"world","created_at":"2026-05-20T10:05:00.000Z","indexed_at":"2026-05-20T10:05:01.000Z","langs":["ja"],"reply":null,"facets":[],"embed":{"kind":null},"like_count":0,"repost_count":0,"reply_count":0}
      JSONL
      status = instance_double(Process::Status, success?: true, exitstatus: 0)
      expected_cmd = [
        "mise", "exec", "--", "bundle", "exec", "exe/tempest",
        "feed", "me", "--format=json", "--limit", "100",
        "--since", "2026-05-20T00:00:00+09:00",
        "--until", "2026-05-20T23:59:59+09:00"
      ]
      expect(Open3).to receive(:capture3)
        .with(*expected_cmd, chdir: tempest_repo.to_s)
        .and_return([stdout, "", status])

      runner = described_class.new(tempest_repo: tempest_repo)
      posts = runner.feed_me(
        since: Time.new(2026, 5, 20, 0, 0, 0, "+09:00"),
        until_at: Time.new(2026, 5, 20, 23, 59, 59, "+09:00"),
        limit: 100
      )

      expect(posts.size).to eq(2)
      expect(posts[0]["text"]).to eq("hello")
      expect(posts[1]["text"]).to eq("world")
    end

    it "includes --user only when handle is set" do
      status = instance_double(Process::Status, success?: true, exitstatus: 0)
      expect(Open3).to receive(:capture3) do |*args, **|
        expect(args).to include("--user", "ason.as")
        ["", "", status]
      end

      runner = described_class.new(tempest_repo: tempest_repo, handle: "ason.as")
      runner.feed_me(since: nil, until_at: nil, limit: 10)
    end

    it "raises when tempest exits non-zero" do
      status = instance_double(Process::Status, success?: false, exitstatus: 1)
      allow(Open3).to receive(:capture3).and_return(["", "boom", status])

      runner = described_class.new(tempest_repo: tempest_repo)

      expect {
        runner.feed_me(since: nil, until_at: nil, limit: 10)
      }.to raise_error(/tempest exited 1.*boom/)
    end

    it "skips empty lines in stdout" do
      stdout = <<~JSONL


        {"uri":"at://did:plc:foo/app.bsky.feed.post/abc","cid":"c1","author":{"did":"did:plc:foo","handle":"ason.as","display_name":"asonas"},"text":"x","created_at":"2026-05-20T10:00:00.000Z","indexed_at":"2026-05-20T10:00:01.000Z","langs":[],"reply":null,"facets":[],"embed":{"kind":null},"like_count":0,"repost_count":0,"reply_count":0}

      JSONL
      status = instance_double(Process::Status, success?: true, exitstatus: 0)
      allow(Open3).to receive(:capture3).and_return([stdout, "", status])

      runner = described_class.new(tempest_repo: tempest_repo)
      posts = runner.feed_me(since: nil, until_at: nil, limit: 10)

      expect(posts.size).to eq(1)
      expect(posts.first["text"]).to eq("x")
    end
  end
end
