# frozen_string_literal: true

require "activities/event"
require "activities/renderer"

RSpec.describe Activities::Renderer do
  let(:date) { Date.new(2026, 5, 15) }

  it "reads .cache files for the date, dedupes by id, and writes per-source sections" do
    with_tmpdir do |root|
      cache_root = root.join("cache")
      vault_root = root.join("vault")

      cache_root.join("github").mkpath
      gh_file = cache_root.join("github/2026-05-15.jsonl")
      ev = Activities::Event.new(
        id: "github:event:1",
        source: "github",
        kind: "pr.opened",
        ts: Time.parse("2026-05-15T10:15:00+09:00"),
        title: "Add activities collector",
        url: "https://github.com/asonas/dotfiles/pull/42",
        attrs: { "repo" => "asonas/dotfiles", "number" => 42 }
      )
      # Same event written twice to ensure dedupe
      gh_file.write("#{ev.to_jsonl}\n#{ev.to_jsonl}\n")

      renderer = described_class.new(cache_root: cache_root, vault_root: vault_root)
      renderer.render(date: date, sources: ["github"], now: Time.parse("2026-05-15T17:45:00+09:00"))

      content = vault_root.join("2026-05-15.md").read
      expect(content).to include("<!-- BEGIN: github -->")
      expect(content).to include("- 10:15 [[asonas/dotfiles]] PR [#42]")
      # Dedupe: only one bullet for the same id
      expect(content.scan("PR [#42]").size).to eq(1)
    end
  end
end
