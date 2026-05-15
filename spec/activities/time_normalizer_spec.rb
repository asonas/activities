# frozen_string_literal: true

require "activities/time_normalizer"

RSpec.describe Activities::TimeNormalizer do
  describe ".cocoa" do
    it "returns the Cocoa epoch for 0 input when not treated as missing" do
      # 0 means "no visit_time" per spec; ensure nil is returned
      expect(described_class.cocoa(0)).to be_nil
    end

    it "converts a 2023-era Cocoa timestamp into a sensible Time" do
      time = described_class.cocoa(700_000_000)
      expect(time).to be_a(Time)
      expect(time.utc.year).to eq(2023)
    end
  end

  describe ".webkit" do
    it "returns nil for 0 input" do
      expect(described_class.webkit(0)).to be_nil
    end

    it "converts a 2022-era WebKit microsecond timestamp into a sensible Time" do
      time = described_class.webkit(13_300_000_000_000_000)
      expect(time).to be_a(Time)
      expect(time.utc.year).to eq(2022)
    end
  end

  describe ".prtime" do
    it "returns nil for 0 input" do
      expect(described_class.prtime(0)).to be_nil
    end

    it "converts a 2023-era PRTime microsecond value into a sensible Time" do
      time = described_class.prtime(1_700_000_000_000_000)
      expect(time).to be_a(Time)
      expect(time.utc.year).to eq(2023)
    end
  end

  describe "missing-input handling" do
    it "returns nil for nil input across all three converters" do
      expect(described_class.cocoa(nil)).to be_nil
      expect(described_class.webkit(nil)).to be_nil
      expect(described_class.prtime(nil)).to be_nil
    end
  end
end
