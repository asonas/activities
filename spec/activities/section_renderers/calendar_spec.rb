# frozen_string_literal: true

require "activities/event"
require "activities/renderer"
require "activities/section_renderers/calendar"

RSpec.describe Activities::SectionRenderers::Calendar do
  def event(id:, title:, start_at:, end_at: nil, all_day: false, url: nil)
    Activities::Event.new(
      id: id,
      source: "calendar",
      kind: "event",
      ts: Time.iso8601(start_at),
      title: title,
      url: url,
      attrs: { "start" => start_at, "end" => end_at, "all_day" => all_day }.compact
    )
  end

  it "is registered in Activities::Renderer" do
    expect(Activities::Renderer::SECTION_RENDERERS["calendar"]).to eq(described_class)
  end

  it "renders empty placeholder when there are no events" do
    body = described_class.new.render([])
    expect(body).to eq("## カレンダー\n\n_予定なし_\n")
  end

  it "renders an event with start and end as HH:MM-HH:MM" do
    events = [event(
      id: "calendar:event:a",
      title: "朝会",
      start_at: "2026-05-17T10:00:00+09:00",
      end_at: "2026-05-17T10:30:00+09:00"
    )]
    body = described_class.new.render(events)
    expect(body).to start_with("## カレンダー\n\n| 時刻 | 予定 |\n|------|------|\n")
    expect(body).to include("| 10:00-10:30 | 朝会 |\n")
    expect(body.end_with?("\n")).to be(true)
  end

  it "renders an event with no end time as HH:MM only" do
    events = [event(
      id: "calendar:event:b",
      title: "メモ",
      start_at: "2026-05-17T09:15:00+09:00",
      end_at: nil
    )]
    body = described_class.new.render(events)
    expect(body).to include("| 09:15 | メモ |\n")
  end

  it "renders an all-day event with 終日 label" do
    events = [event(
      id: "calendar:event:c",
      title: "祝日",
      start_at: "2026-05-17T00:00:00+09:00",
      all_day: true
    )]
    body = described_class.new.render(events)
    expect(body).to include("| 終日 | 祝日 |\n")
  end

  it "sorts events by start time ascending" do
    events = [
      event(id: "calendar:event:late", title: "1on1", start_at: "2026-05-17T14:00:00+09:00", end_at: "2026-05-17T15:00:00+09:00"),
      event(id: "calendar:event:early", title: "朝会", start_at: "2026-05-17T10:00:00+09:00", end_at: "2026-05-17T10:30:00+09:00")
    ]
    body = described_class.new.render(events)
    early_idx = body.index("朝会")
    late_idx = body.index("1on1")
    expect(early_idx).to be < late_idx
  end

  it "falls back to (無題) when title is nil" do
    events = [event(
      id: "calendar:event:d",
      title: nil,
      start_at: "2026-05-17T11:00:00+09:00",
      end_at: "2026-05-17T11:30:00+09:00"
    )]
    body = described_class.new.render(events)
    expect(body).to include("| 11:00-11:30 | (無題) |\n")
  end

  it "renders times in JST regardless of input timezone" do
    events = [event(
      id: "calendar:event:utc",
      title: "海外会議",
      start_at: "2026-05-17T01:00:00+00:00",
      end_at: "2026-05-17T02:00:00+00:00"
    )]
    body = described_class.new.render(events)
    expect(body).to include("| 10:00-11:00 | 海外会議 |\n")
  end
end
