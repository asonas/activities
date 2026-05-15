# frozen_string_literal: true

require "collectors/claude_code"

RSpec.describe Collectors::ClaudeCode do
  it "ingests sessions from sessions-index.json across project directories" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")

      proj1 = claude_root.join("-Users-asonas-workspace-ivry-monorepo-design")
      proj1.mkpath
      proj1.join("sessions-index.json").write(JSON.dump(
        "version" => 1,
        "entries" => [
          {
            "sessionId" => "abc",
            "projectPath" => "/Users/asonas/workspace/ivry-monorepo-design",
            "created" => "2026-05-15T09:00:00+09:00",
            "modified" => "2026-05-15T10:30:00+09:00",
            "messageCount" => 45,
            "isSidechain" => false
          },
          {
            "sessionId" => "old",
            "projectPath" => "/Users/asonas/workspace/ivry-monorepo-design",
            "created" => "2026-05-10T09:00:00+09:00",
            "modified" => "2026-05-10T10:00:00+09:00",
            "messageCount" => 5,
            "isSidechain" => false
          }
        ]
      ))

      proj2 = claude_root.join("-Users-asonas-workspace-personal-feed")
      proj2.mkpath
      proj2.join("sessions-index.json").write(JSON.dump(
        "version" => 1,
        "entries" => [
          {
            "sessionId" => "def",
            "projectPath" => "/Users/asonas/workspace/personal-feed",
            "created" => "2026-05-15T13:00:00+09:00",
            "modified" => "2026-05-15T14:00:00+09:00",
            "messageCount" => 12,
            "isSidechain" => false
          },
          {
            "sessionId" => "side",
            "projectPath" => "/Users/asonas/workspace/personal-feed",
            "created" => "2026-05-15T13:30:00+09:00",
            "modified" => "2026-05-15T13:35:00+09:00",
            "messageCount" => 2,
            "isSidechain" => true
          }
        ]
      ))

      collector = described_class.new(
        cache_root: cache_root,
        state_root: state_root,
        claude_projects_root: claude_root
      )
      collector.run(now: Time.parse("2026-05-15T18:00:00+09:00"))

      out = cache_root.join("claude_code/2026-05-15.jsonl").each_line.map { |l| JSON.parse(l) }
      ids = out.map { |h| h.fetch("id") }
      expect(ids).to contain_exactly("claude_code:session:abc", "claude_code:session:def")
      abc = out.find { |h| h["id"] == "claude_code:session:abc" }
      expect(abc.fetch("attrs").fetch("project_path")).to eq("/Users/asonas/workspace/ivry-monorepo-design")
      expect(abc.fetch("attrs").fetch("message_count")).to eq(45)
      expect(abc.fetch("attrs").fetch("ended_at")).to eq("2026-05-15T10:30:00+09:00")
    end
  end

  it "is idempotent — running twice does not duplicate cache lines" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")
      proj = claude_root.join("-Users-asonas-workspace-foo")
      proj.mkpath
      proj.join("sessions-index.json").write(JSON.dump(
        "version" => 1,
        "entries" => [{
          "sessionId" => "s1",
          "projectPath" => "/Users/asonas/workspace/foo",
          "created" => "2026-05-15T09:00:00+09:00",
          "modified" => "2026-05-15T09:30:00+09:00",
          "messageCount" => 3,
          "isSidechain" => false
        }]
      ))

      collector = described_class.new(cache_root: cache_root, state_root: state_root, claude_projects_root: claude_root)
      collector.run(now: Time.parse("2026-05-15T10:00:00+09:00"))
      collector.run(now: Time.parse("2026-05-15T11:00:00+09:00"))

      lines = cache_root.join("claude_code/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(1)
    end
  end
end
