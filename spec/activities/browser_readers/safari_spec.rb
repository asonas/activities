# frozen_string_literal: true

require "activities/browser_readers/safari"

RSpec.describe Activities::BrowserReaders::Safari do
  let(:fixture_sql) do
    File.read(File.expand_path("../../fixtures/safari_history.sql", __dir__))
  end
  let(:tmpdir) { Pathname.new(Dir.mktmpdir) }
  let(:history_path) { tmpdir.join("History.db") }

  before do
    db = SQLite3::Database.new(history_path.to_s)
    db.execute_batch(fixture_sql)
    db.close
  end

  after do
    FileUtils.remove_entry(tmpdir) if tmpdir.exist?
  end

  def build_reader(path: history_path)
    described_class.new(history_path: path)
  end

  describe "#read" do
    it "returns all visits when since: is nil" do
      visits = build_reader.read(since: nil)

      expect(visits.length).to eq(3)
      expect(visits.map(&:browser).uniq).to eq(["safari"])

      foo = visits.find { |v| v.url == "https://example.com/foo" }
      expect(foo.title).to eq("Foo Page")
      expect(foo.visit_count).to eq(3)
      expect(foo.visited_at).to eq(Time.utc(2026, 5, 14, 12, 0, 0))

      bar = visits.find { |v| v.url == "https://example.com/bar" }
      expect(bar.title).to eq("Bar Page")
      expect(bar.visit_count).to eq(1)
      expect(bar.visited_at).to eq(Time.utc(2026, 5, 15, 3, 0, 0))

      ruby = visits.find { |v| v.url == "https://www.ruby-lang.org/" }
      expect(ruby.title).to eq("Ruby")
      expect(ruby.visit_count).to eq(7)
      expect(ruby.visited_at).to eq(Time.utc(2026, 5, 15, 9, 0, 0))
    end

    it "filters visits by since:" do
      visits = build_reader.read(since: Time.utc(2026, 5, 15, 0, 0, 0))

      urls = visits.map(&:url)
      expect(urls).to contain_exactly(
        "https://example.com/bar",
        "https://www.ruby-lang.org/"
      )
    end

    it "does not modify the original History.db file" do
      original_mtime = history_path.mtime
      original_size = history_path.size

      build_reader.read

      # Allow the filesystem a moment in case of HFS-style granularity.
      expect(history_path.mtime).to eq(original_mtime)
      expect(history_path.size).to eq(original_size)
    end

    it "returns an empty array when the History.db file does not exist" do
      missing = tmpdir.join("does-not-exist.db")
      reader = build_reader(path: missing)

      expect(reader.read).to eq([])
      expect(reader.read(since: Time.utc(2026, 5, 15))).to eq([])
    end

    it "uses history_visits.id (not history_items.id) as source_id" do
      visits = build_reader.read

      source_ids = visits.map(&:source_id)
      expect(source_ids).to contain_exactly("100", "101", "102")
    end
  end
end
