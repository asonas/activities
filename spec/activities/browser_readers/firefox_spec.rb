# frozen_string_literal: true

require "activities/browser_readers/firefox"

RSpec.describe Activities::BrowserReaders::Firefox do
  let(:fixture_sql) do
    File.read(File.expand_path("../../fixtures/firefox_places.sql", __dir__))
  end
  let(:tmpdir) { Pathname.new(Dir.mktmpdir) }
  let(:profiles_dir) { tmpdir }

  after do
    FileUtils.remove_entry(tmpdir) if tmpdir.exist?
  end

  def create_profile(name, sql)
    profile_dir = profiles_dir.join(name)
    FileUtils.mkdir_p(profile_dir)
    places_path = profile_dir.join("places.sqlite")
    db = SQLite3::Database.new(places_path.to_s)
    db.execute_batch(sql)
    db.close
    places_path
  end

  describe "#read" do
    it "returns visits with non-null last_visit_date when since: is nil" do
      create_profile("abc.default-release", fixture_sql)

      visits = described_class.new(profiles_dir: profiles_dir).read(since: nil)

      expect(visits.length).to eq(2)
      expect(visits.map(&:browser).uniq).to eq(["firefox"])

      first = visits.find { |v| v.url == "https://example.com/f1" }
      expect(first.title).to eq("Fox One")
      expect(first.visit_count).to eq(4)
      expect(first.visited_at).to eq(Time.utc(2026, 5, 14, 12, 0, 0))

      second = visits.find { |v| v.url == "https://example.com/f2" }
      expect(second.title).to eq("Fox Two")
      expect(second.visit_count).to eq(1)
      expect(second.visited_at).to eq(Time.utc(2026, 5, 15, 9, 0, 0))
    end

    it "filters visits by since:" do
      create_profile("abc.default-release", fixture_sql)

      visits = described_class.new(profiles_dir: profiles_dir)
        .read(since: Time.utc(2026, 5, 15, 0, 0, 0))

      urls = visits.map(&:url)
      expect(urls).to contain_exactly("https://example.com/f2")
    end

    it "uses profile_path: directly when provided and skips globbing" do
      # Create a stray .default directory that should NOT be used.
      decoy_sql = <<~SQL
        CREATE TABLE moz_places (
          id INTEGER PRIMARY KEY,
          url TEXT NOT NULL,
          title TEXT,
          visit_count INTEGER,
          last_visit_date INTEGER
        );
        INSERT INTO moz_places (id, url, title, visit_count, last_visit_date) VALUES
          (99, 'https://decoy.example.com/', 'Decoy', 1, 1778800000000000);
      SQL
      create_profile("decoy.default-release", decoy_sql)

      direct_path = tmpdir.join("explicit-places.sqlite")
      db = SQLite3::Database.new(direct_path.to_s)
      db.execute_batch(fixture_sql)
      db.close

      visits = described_class.new(
        profiles_dir: profiles_dir,
        profile_path: direct_path
      ).read

      expect(visits.map(&:url)).to contain_exactly(
        "https://example.com/f1",
        "https://example.com/f2"
      )
    end

    it "picks the profile whose places.sqlite has the newest mtime when multiple match" do
      older_sql = <<~SQL
        CREATE TABLE moz_places (
          id INTEGER PRIMARY KEY,
          url TEXT NOT NULL,
          title TEXT,
          visit_count INTEGER,
          last_visit_date INTEGER
        );
        INSERT INTO moz_places (id, url, title, visit_count, last_visit_date) VALUES
          (50, 'https://old.example.com/', 'Old Profile', 1, 1778760000000000);
      SQL

      newer_places = create_profile("abc.default-release", fixture_sql)
      older_places = create_profile("xyz.default", older_sql)

      # Force the older profile's sqlite mtime far in the past.
      past = Time.utc(2020, 1, 1, 0, 0, 0)
      File.utime(past, past, older_places.to_s)

      visits = described_class.new(profiles_dir: profiles_dir).read

      expect(visits.map(&:url)).to contain_exactly(
        "https://example.com/f1",
        "https://example.com/f2"
      )
    end

    it "returns [] when no *.default* directory exists" do
      # Create a non-matching directory.
      FileUtils.mkdir_p(profiles_dir.join("not-a-profile"))

      visits = described_class.new(profiles_dir: profiles_dir).read

      expect(visits).to eq([])
    end

    it "does not modify the original places.sqlite file" do
      places_path = create_profile("abc.default-release", fixture_sql)
      original_mtime = places_path.mtime
      original_size = places_path.size

      described_class.new(profiles_dir: profiles_dir).read

      expect(places_path.mtime).to eq(original_mtime)
      expect(places_path.size).to eq(original_size)
    end

    it "uses moz_places.id as source_id (string)" do
      create_profile("abc.default-release", fixture_sql)

      visits = described_class.new(profiles_dir: profiles_dir).read

      expect(visits.map(&:source_id)).to contain_exactly("1", "2")
    end
  end
end
