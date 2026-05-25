# frozen_string_literal: true

require "activities/event"
require "activities/section_renderers/scrapbox"

RSpec.describe Activities::SectionRenderers::Scrapbox do
  def page_event(title:, ts:, summary: "", url: nil, project: "asonas-memo")
    Activities::Event.new(
      id: "scrapbox:page:#{title}",
      source: "scrapbox",
      kind: "update",
      ts: ts,
      title: title,
      url: url || "https://scrapbox.io/#{project}/#{title}",
      attrs: {
        "summary" => summary,
        "lines_count" => 10,
        "chars_count" => 200,
        "project" => project
      }
    )
  end

  it "renders an empty placeholder when there are no events" do
    body = described_class.new.render([])
    expect(body).to eq("## Scrapbox\n\n_イベントなし_\n")
  end

  it "renders title with summary and permalink" do
    events = [
      page_event(
        title: "2026-05-25",
        ts: Time.parse("2026-05-25T09:30:00+09:00"),
        summary: "国会議事堂の見学会にお呼ばれした"
      )
    ]
    body = described_class.new.render(events)
    expect(body).to include("## Scrapbox")
    expect(body).to include("09:30 [2026-05-25](https://scrapbox.io/asonas-memo/2026-05-25) — 国会議事堂の見学会にお呼ばれした")
  end

  it "renders title and link only when summary is empty" do
    events = [
      page_event(
        title: "stub",
        ts: Time.parse("2026-05-25T10:00:00+09:00"),
        summary: ""
      )
    ]
    body = described_class.new.render(events)
    expect(body).to include("10:00 [stub](https://scrapbox.io/asonas-memo/stub)")
    expect(body).not_to include("—")
  end

  it "truncates long summaries" do
    long = "あ" * 200
    events = [
      page_event(
        title: "longone",
        ts: Time.parse("2026-05-25T11:00:00+09:00"),
        summary: long
      )
    ]
    body = described_class.new.render(events)
    expect(body).to include("…")
    expect(body.lines.find { |l| l.include?("longone") }.length).to be < 200
  end

  it "sorts events by ts ascending" do
    events = [
      page_event(title: "later", ts: Time.parse("2026-05-25T15:00:00+09:00"), summary: "b"),
      page_event(title: "earlier", ts: Time.parse("2026-05-25T09:00:00+09:00"), summary: "a")
    ]
    body = described_class.new.render(events)
    earlier_idx = body.index("earlier")
    later_idx = body.index("later")
    expect(earlier_idx).to be < later_idx
  end
end
