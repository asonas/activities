# frozen_string_literal: true

require "spec_helper"
require "activities/snapshot"

RSpec.describe Activities::Snapshot do
  let(:calls) { [] }
  let(:fake_collector_class) do
    Class.new do
      def initialize(name, calls)
        @name = name
        @calls = calls
      end

      def run(now:)
        @calls << [:run, @name, now]
      end
    end
  end

  let(:fake_renderer) do
    captured = calls
    obj = Object.new
    obj.define_singleton_method(:render) do |date:, sources:, now:|
      captured << [:render, date, sources, now]
    end
    obj
  end

  let(:registry) do
    {
      "bluesky" => -> { fake_collector_class.new("bluesky", calls) },
      "github" => -> { fake_collector_class.new("github", calls) }
    }
  end

  it "collects each selected source, then renders each date" do
    snap = described_class.new(registry: registry, renderer: fake_renderer)
    snap.run(
      sources: ["bluesky"],
      dates: [Date.new(2026, 5, 24), Date.new(2026, 5, 25)],
      now: Time.at(0)
    )

    expect(calls).to eq([
                          [:run, "bluesky", Time.at(0)],
                          [:render, Date.new(2026, 5, 24), ["bluesky"], Time.at(0)],
                          [:render, Date.new(2026, 5, 25), ["bluesky"], Time.at(0)]
                        ])
  end

  it "defaults to all registry sources when sources is nil" do
    snap = described_class.new(registry: registry, renderer: fake_renderer)
    snap.run(sources: nil, dates: [Date.new(2026, 5, 25)], now: Time.at(0))

    collected = calls.select { |c| c[0] == :run }.map { |c| c[1] }
    expect(collected).to contain_exactly("bluesky", "github")
  end

  it "deduplicates dates when the same date is passed twice" do
    snap = described_class.new(registry: registry, renderer: fake_renderer)
    snap.run(
      sources: ["bluesky"],
      dates: [Date.new(2026, 5, 25), Date.new(2026, 5, 25)],
      now: Time.at(0)
    )

    render_dates = calls.select { |c| c[0] == :render }.map { |c| c[1] }
    expect(render_dates).to eq([Date.new(2026, 5, 25)])
  end

  it "raises ArgumentError on unknown source" do
    snap = described_class.new(registry: registry, renderer: fake_renderer)
    expect {
      snap.run(sources: ["unknown"], dates: [Date.today], now: Time.at(0))
    }.to raise_error(ArgumentError, /unknown source/)
  end

  describe ".parse_date" do
    it "resolves 'today'" do
      expect(described_class.parse_date("today", today: Date.new(2026, 5, 25))).to eq(Date.new(2026, 5, 25))
    end

    it "resolves 'yesterday'" do
      expect(described_class.parse_date("yesterday", today: Date.new(2026, 5, 25))).to eq(Date.new(2026, 5, 24))
    end

    it "parses ISO date strings" do
      expect(described_class.parse_date("2026-05-20")).to eq(Date.new(2026, 5, 20))
    end
  end
end
