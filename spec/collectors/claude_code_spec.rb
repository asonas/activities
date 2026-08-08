# frozen_string_literal: true

require "securerandom"
require "collectors/claude_code"

RSpec.describe Collectors::ClaudeCode do
  def write_jsonl(path, entries)
    path.parent.mkpath
    File.open(path, "w") do |f|
      entries.each { |e| f.puts(JSON.dump(e)) }
    end
  end

  def user_entry(session_id:, cwd:, timestamp:, text: "hi", is_sidechain: false)
    {
      "parentUuid" => nil,
      "isSidechain" => is_sidechain,
      "type" => "user",
      "message" => { "role" => "user", "content" => text },
      "timestamp" => timestamp,
      "uuid" => SecureRandom.uuid,
      "cwd" => cwd,
      "sessionId" => session_id,
      "version" => "2.1.150"
    }
  end

  def assistant_entry(session_id:, cwd:, timestamp:, is_sidechain: false)
    {
      "parentUuid" => SecureRandom.uuid,
      "isSidechain" => is_sidechain,
      "type" => "assistant",
      "message" => { "role" => "assistant", "content" => "ok" },
      "timestamp" => timestamp,
      "uuid" => SecureRandom.uuid,
      "cwd" => cwd,
      "sessionId" => session_id,
      "version" => "2.1.150"
    }
  end

  it "ingests today's sessions from per-session jsonl files across project directories" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")

      proj1 = claude_root.join("-Users-asonas-workspace-ivry-monorepo-design")
      write_jsonl(proj1.join("abc.jsonl"), [
        { "type" => "ai-title", "aiTitle" => "Refactor monorepo", "sessionId" => "abc" },
        user_entry(session_id: "abc", cwd: "/Users/asonas/workspace/ivry-monorepo-design", timestamp: "2026-05-15T00:00:00.000Z", text: "let's refactor"),
        assistant_entry(session_id: "abc", cwd: "/Users/asonas/workspace/ivry-monorepo-design", timestamp: "2026-05-15T00:05:00.000Z"),
        user_entry(session_id: "abc", cwd: "/Users/asonas/workspace/ivry-monorepo-design", timestamp: "2026-05-15T00:10:00.000Z", text: "next step"),
        assistant_entry(session_id: "abc", cwd: "/Users/asonas/workspace/ivry-monorepo-design", timestamp: "2026-05-15T01:30:00.000Z")
      ])
      # Yesterday — should be excluded
      write_jsonl(proj1.join("old.jsonl"), [
        user_entry(session_id: "old", cwd: "/Users/asonas/workspace/ivry-monorepo-design", timestamp: "2026-05-14T00:00:00.000Z"),
        assistant_entry(session_id: "old", cwd: "/Users/asonas/workspace/ivry-monorepo-design", timestamp: "2026-05-14T00:30:00.000Z")
      ])

      proj2 = claude_root.join("-Users-asonas-workspace-personal-feed")
      write_jsonl(proj2.join("def.jsonl"), [
        user_entry(session_id: "def", cwd: "/Users/asonas/workspace/personal-feed", timestamp: "2026-05-15T04:00:00.000Z"),
        assistant_entry(session_id: "def", cwd: "/Users/asonas/workspace/personal-feed", timestamp: "2026-05-15T05:00:00.000Z")
      ])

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
      expect(abc.fetch("attrs").fetch("message_count")).to eq(4)
      expect(abc.fetch("attrs").fetch("started_at")).to eq("2026-05-15T00:00:00.000Z")
      expect(abc.fetch("attrs").fetch("ended_at")).to eq("2026-05-15T01:30:00.000Z")
      expect(abc.fetch("title")).to eq("Refactor monorepo")
    end
  end

  it "excludes sidechain entries from message_count but still ingests the session" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")

      proj = claude_root.join("-Users-asonas-workspace-foo")
      write_jsonl(proj.join("s1.jsonl"), [
        user_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:00:00.000Z"),
        assistant_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:01:00.000Z"),
        user_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:02:00.000Z", is_sidechain: true),
        assistant_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:03:00.000Z", is_sidechain: true),
        user_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:04:00.000Z")
      ])

      collector = described_class.new(cache_root: cache_root, state_root: state_root, claude_projects_root: claude_root)
      collector.run(now: Time.parse("2026-05-15T10:00:00+09:00"))

      out = cache_root.join("claude_code/2026-05-15.jsonl").each_line.map { |l| JSON.parse(l) }
      expect(out.size).to eq(1)
      expect(out[0].fetch("attrs").fetch("message_count")).to eq(3)
    end
  end

  it "falls back to last-prompt for title when ai-title is absent" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")

      proj = claude_root.join("-Users-asonas-workspace-foo")
      write_jsonl(proj.join("s1.jsonl"), [
        { "type" => "last-prompt", "lastPrompt" => "ask something", "sessionId" => "s1" },
        user_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:00:00.000Z"),
        assistant_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:01:00.000Z")
      ])

      collector = described_class.new(cache_root: cache_root, state_root: state_root, claude_projects_root: claude_root)
      collector.run(now: Time.parse("2026-05-15T10:00:00+09:00"))

      out = cache_root.join("claude_code/2026-05-15.jsonl").each_line.map { |l| JSON.parse(l) }
      expect(out[0].fetch("title")).to eq("ask something")
    end
  end

  it "skips jsonl files with no user/assistant entries" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")

      proj = claude_root.join("-Users-asonas-workspace-foo")
      write_jsonl(proj.join("empty.jsonl"), [
        { "type" => "last-prompt", "lastPrompt" => "x", "sessionId" => "empty" },
        { "type" => "permission-mode", "permissionMode" => "auto", "sessionId" => "empty" }
      ])

      collector = described_class.new(cache_root: cache_root, state_root: state_root, claude_projects_root: claude_root)
      collector.run(now: Time.parse("2026-05-15T10:00:00+09:00"))

      path = cache_root.join("claude_code/2026-05-15.jsonl")
      expect(path.exist?).to be(false)
    end
  end

  it "is idempotent — running twice does not duplicate cache lines" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      state_root = root.join("state")
      claude_root = root.join("claude/projects")

      proj = claude_root.join("-Users-asonas-workspace-foo")
      write_jsonl(proj.join("s1.jsonl"), [
        user_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:00:00.000Z"),
        assistant_entry(session_id: "s1", cwd: "/Users/asonas/workspace/foo", timestamp: "2026-05-15T00:30:00.000Z")
      ])

      collector = described_class.new(cache_root: cache_root, state_root: state_root, claude_projects_root: claude_root)
      collector.run(now: Time.parse("2026-05-15T10:00:00+09:00"))
      collector.run(now: Time.parse("2026-05-15T11:00:00+09:00"))

      lines = cache_root.join("claude_code/2026-05-15.jsonl").each_line.to_a
      expect(lines.size).to eq(1)
    end
  end
end
