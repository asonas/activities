# frozen_string_literal: true

require "activities/event"
require "activities/renderer"

RSpec.describe Activities::Renderer do
  let(:date) { Date.new(2026, 5, 15) }

  def write_session(cache_root, started)
    cache_root.join("claude_code").mkpath
    ev = Activities::Event.new(
      id: "claude_code:#{started}", source: "claude_code", kind: "session",
      ts: Time.parse(started), title: "s", url: nil,
      attrs: { "started_at" => started, "ended_at" => started, "project_path" => "/x/proj", "message_count" => 3 }
    )
    cache_root.join("claude_code/2026-05-15.jsonl").write("#{ev.to_jsonl}\n")
  end

  # Machines share the vault through Obsidian Sync but each sees only its own
  # sessions and browser history.
  it "keeps each machine's local sources in its own section" do
    with_tmpdir do |root|
      vault_root = root.join("vault")
      write_session(root.join("a"), "2026-05-15T10:00:00+09:00")
      write_session(root.join("b"), "2026-05-15T11:00:00+09:00")

      described_class.new(cache_root: root.join("a"), vault_root: vault_root, host: "mac-a")
                     .render(date: date, sources: ["claude_code"])
      described_class.new(cache_root: root.join("b"), vault_root: vault_root, host: "mac-b")
                     .render(date: date, sources: ["claude_code"])

      content = vault_root.join("2026-05-15.md").read
      expect(content).to include("<!-- BEGIN: claude_code@mac-a -->\n## Claude Code (mac-a)\n")
      expect(content).to include("<!-- BEGIN: claude_code@mac-b -->\n## Claude Code (mac-b)\n")
      expect(content).to include("- 10:00-10:00")
      expect(content).to include("- 11:00-11:00")
    end
  end

  it "takes over the section written before machine names were recorded" do
    with_tmpdir do |root|
      vault_root = root.join("vault")
      vault_root.mkpath
      vault_root.join("2026-05-15.md").write(<<~MD)
        ---
        type: activity
        sources_updated:
          claude_code: '2026-05-15T09:00:00+09:00'
        ---

        <!-- BEGIN: claude_code -->
        ## Claude Code

        - old
        <!-- END: claude_code -->
        <!-- BEGIN: github -->
        ## GitHub
        <!-- END: github -->
      MD
      write_session(root.join("a"), "2026-05-15T10:00:00+09:00")

      described_class.new(cache_root: root.join("a"), vault_root: vault_root, host: "mac-a")
                     .render(date: date, sources: ["claude_code"])

      content = vault_root.join("2026-05-15.md").read
      expect(content).not_to include("<!-- BEGIN: claude_code -->")
      expect(content).not_to include("- old")
      expect(content.index("BEGIN: claude_code@mac-a")).to be < content.index("BEGIN: github")
      expect(content).not_to match(/^  claude_code:/)
    end
  end

  it "keeps account-wide sources in one shared section" do
    with_tmpdir do |root|
      vault_root = root.join("vault")
      described_class.new(cache_root: root.join("a"), vault_root: vault_root, host: "mac-a")
                     .render(date: date, sources: ["github"])

      expect(vault_root.join("2026-05-15.md").read).to include("<!-- BEGIN: github -->")
    end
  end
end
