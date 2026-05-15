# frozen_string_literal: true

require "activities/event"
require "activities/section_renderers/github"

RSpec.describe Activities::SectionRenderers::GitHub do
  it "renders an empty section when no events" do
    body = described_class.new.render([])
    expect(body).to eq("## GitHub\n\n_イベントなし_\n")
  end

  it "renders pr.opened, pr.reviewed and push events with timestamps and repo wikilinks" do
    events = [
      Activities::Event.new(
        id: "github:event:1",
        source: "github",
        kind: "pr.opened",
        ts: Time.parse("2026-05-15T10:15:00+09:00"),
        title: "Add activities collector",
        url: "https://github.com/asonas/dotfiles/pull/42",
        attrs: { "repo" => "asonas/dotfiles", "number" => 42 }
      ),
      Activities::Event.new(
        id: "github:event:2",
        source: "github",
        kind: "pr.reviewed",
        ts: Time.parse("2026-05-15T14:30:00+09:00"),
        title: "Refactor monorepo build",
        url: "https://github.com/ivry-inc/foo/pull/341",
        attrs: { "repo" => "ivry-inc/foo", "number" => 341, "state" => "approved" }
      ),
      Activities::Event.new(
        id: "github:event:3",
        source: "github",
        kind: "push",
        ts: Time.parse("2026-05-15T16:02:00+09:00"),
        title: nil,
        url: nil,
        attrs: { "repo" => "asonas/dotfiles", "ref" => "refs/heads/feature/activities", "commits" => 3 }
      )
    ]

    body = described_class.new.render(events)
    expect(body).to include("## GitHub")
    expect(body).to include("10:15 [[asonas/dotfiles]] PR [#42](https://github.com/asonas/dotfiles/pull/42) opened: \"Add activities collector\"")
    expect(body).to include("14:30 [[ivry-inc/foo]] PR [#341](https://github.com/ivry-inc/foo/pull/341) reviewed (approved)")
    expect(body).to include("16:02 [[asonas/dotfiles]] pushed 3 commits to `feature/activities`")
  end
end
