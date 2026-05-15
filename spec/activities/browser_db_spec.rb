# frozen_string_literal: true

require "activities/browser_db"
require "activities/visit"

RSpec.describe Activities::BrowserDB do
  let(:tmpdir) { Pathname.new(Dir.mktmpdir) }
  let(:db_path) { tmpdir.join("nested/browser.db") }
  let(:db) { described_class.new(db_path) }

  after do
    db.close
    FileUtils.remove_entry(tmpdir)
  end

  def build_visit(overrides = {})
    Activities::Visit.new(
      browser: overrides.fetch(:browser, "safari"),
      url: overrides.fetch(:url, "https://example.com/ruby-tutorial"),
      title: overrides.fetch(:title, "Ruby Tutorial"),
      visited_at: overrides.fetch(:visited_at, Time.parse("2026-05-15T10:00:00+09:00")),
      visit_count: overrides.fetch(:visit_count, 3),
      source_id: overrides.fetch(:source_id, "1")
    )
  end

  describe "#bootstrap!" do
    it "creates visits and visits_fts tables on a fresh path" do
      db.bootstrap!

      tables = db.send(:connection).execute(
        "SELECT name FROM sqlite_master WHERE type IN ('table','view') ORDER BY name"
      ).map { |row| row[0] }

      expect(tables).to include("visits")
      expect(tables).to include("visits_fts")
    end

    it "is idempotent when called twice" do
      db.bootstrap!
      expect { db.bootstrap! }.not_to raise_error
    end

    it "creates the parent directory if missing" do
      expect(db_path.dirname).not_to exist
      db.bootstrap!
      expect(db_path.dirname).to exist
    end
  end

  describe "#upsert" do
    before { db.bootstrap! }

    it "leaves a single row for the same (browser, source_id) pair and updates fields" do
      db.upsert(build_visit(title: "Old Title", visit_count: 1))
      db.upsert(build_visit(title: "New Title", visit_count: 5))

      rows = db.send(:connection).execute("SELECT title, visit_count FROM visits")
      expect(rows.length).to eq(1)
      expect(rows.first).to eq(["New Title", 5])
    end
  end

  describe "#search" do
    before { db.bootstrap! }

    it "finds rows by URL substring via FTS5" do
      db.upsert(build_visit(url: "https://example.com/ruby-tutorial", source_id: "1"))

      results = db.search("ruby-tutorial")

      expect(results.length).to eq(1)
      expect(results.first).to be_a(Activities::Visit)
      expect(results.first.url).to eq("https://example.com/ruby-tutorial")
    end

    it "finds rows by title token via FTS5" do
      db.upsert(build_visit(title: "Learning Rails", source_id: "1"))

      results = db.search("Rails")

      expect(results.length).to eq(1)
      expect(results.first.title).to eq("Learning Rails")
    end

    it "truncates results to the given limit" do
      5.times do |i|
        db.upsert(build_visit(url: "https://example.com/ruby-#{i}", source_id: i.to_s))
      end

      results = db.search("ruby", limit: 2)
      expect(results.length).to eq(2)
    end

    it "filters by since:" do
      db.upsert(build_visit(
        url: "https://example.com/old-ruby",
        visited_at: Time.parse("2026-05-10T10:00:00+09:00"),
        source_id: "1"
      ))
      db.upsert(build_visit(
        url: "https://example.com/new-ruby",
        visited_at: Time.parse("2026-05-15T10:00:00+09:00"),
        source_id: "2"
      ))

      results = db.search("ruby", since: Time.parse("2026-05-12T00:00:00+09:00"))

      urls = results.map(&:url)
      expect(urls).to contain_exactly("https://example.com/new-ruby")
    end

    it "round-trips Visit fields correctly" do
      visited_at = Time.parse("2026-05-15T10:00:00+09:00")
      db.upsert(build_visit(
        browser: "chrome",
        url: "https://example.com/ruby",
        title: "Ruby",
        visited_at: visited_at,
        visit_count: 7,
        source_id: "abc-123"
      ))

      result = db.search("ruby").first

      expect(result.browser).to eq("chrome")
      expect(result.url).to eq("https://example.com/ruby")
      expect(result.title).to eq("Ruby")
      expect(result.visited_at).to eq(visited_at)
      expect(result.visit_count).to eq(7)
      expect(result.source_id).to eq("abc-123")
    end
  end

  describe "FTS5 availability" do
    # The sqlite3 gem ships SQLite with FTS5 enabled, so on a real DB
    # bootstrap! must succeed. The FTS5NotAvailable branch is exercised
    # by stubbing the private fts5_available? helper.
    it "does not raise on a real SQLite build" do
      expect { db.bootstrap! }.not_to raise_error
    end

    it "raises FTS5NotAvailable when FTS5 is not built into SQLite" do
      allow(db).to receive(:fts5_available?).and_return(false)

      expect { db.bootstrap! }.to raise_error(Activities::BrowserDB::FTS5NotAvailable)
    end
  end
end
