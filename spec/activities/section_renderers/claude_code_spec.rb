# frozen_string_literal: true

require "activities/event"
require "activities/section_renderers/claude_code"

RSpec.describe Activities::SectionRenderers::ClaudeCode do
  it "renders an empty section when no events" do
    body = described_class.new.render([])
    expect(body).to eq("## Claude Code\n\n_セッションなし_\n")
  end

  it "renders sessions grouped by project with duration and turn count" do
    events = [
      Activities::Event.new(
        id: "claude:session:abc",
        source: "claude_code",
        kind: "session",
        ts: Time.parse("2026-05-15T09:00:00+09:00"),
        title: nil,
        url: nil,
        attrs: {
          "project_path" => "/Users/asonas/workspace/ivry-monorepo-design",
          "session_id" => "abc",
          "started_at" => "2026-05-15T09:00:00+09:00",
          "ended_at" => "2026-05-15T10:30:00+09:00",
          "message_count" => 45
        }
      ),
      Activities::Event.new(
        id: "claude:session:def",
        source: "claude_code",
        kind: "session",
        ts: Time.parse("2026-05-15T13:00:00+09:00"),
        title: nil,
        url: nil,
        attrs: {
          "project_path" => "/Users/asonas/workspace/personal-feed",
          "session_id" => "def",
          "started_at" => "2026-05-15T13:00:00+09:00",
          "ended_at" => "2026-05-15T14:00:00+09:00",
          "message_count" => 12
        }
      )
    ]

    body = described_class.new.render(events)
    expect(body).to include("## Claude Code")
    expect(body).to include("09:00-10:30 [[ivry-monorepo-design]] (1h30m, 45 turns)")
    expect(body).to include("13:00-14:00 [[personal-feed]] (1h, 12 turns)")
  end
end
