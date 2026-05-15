# frozen_string_literal: true

require "activities/event"

RSpec.describe Activities::Event do
  let(:event) do
    described_class.new(
      id: "github:event:12345",
      source: "github",
      kind: "pr.opened",
      ts: Time.parse("2026-05-15T10:15:00+09:00"),
      title: "Add activities collector",
      url: "https://github.com/asonas/dotfiles/pull/42",
      attrs: { "repo" => "asonas/dotfiles", "number" => 42 }
    )
  end

  it "serializes to a JSON line with ISO8601 timestamp" do
    line = event.to_jsonl
    parsed = JSON.parse(line)
    expect(parsed.fetch("id")).to eq("github:event:12345")
    expect(parsed.fetch("source")).to eq("github")
    expect(parsed.fetch("ts")).to eq("2026-05-15T10:15:00+09:00")
    expect(parsed.fetch("attrs")).to eq("repo" => "asonas/dotfiles", "number" => 42)
  end

  it "round-trips through to_jsonl / from_jsonl" do
    restored = described_class.from_jsonl(event.to_jsonl)
    expect(restored.id).to eq(event.id)
    expect(restored.source).to eq(event.source)
    expect(restored.kind).to eq(event.kind)
    expect(restored.ts).to eq(event.ts)
    expect(restored.title).to eq(event.title)
    expect(restored.url).to eq(event.url)
    expect(restored.attrs).to eq(event.attrs)
  end
end
