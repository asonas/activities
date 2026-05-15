# frozen_string_literal: true

require "activities/browser_readers/chrome"

RSpec.describe Activities::BrowserReaders::Chrome do
  let(:fixture_sql) do
    File.read(File.expand_path("../../fixtures/chrome_history.sql", __dir__))
  end
  let(:tmpdir) { Pathname.new(Dir.mktmpdir) }
  let(:user_data_dir) { tmpdir }

  before do
    create_profile_history("Default", fixture_sql)
  end

  after do
    FileUtils.remove_entry(tmpdir) if tmpdir.exist?
  end

  def create_profile_history(profile, sql)
    profile_dir = tmpdir.join(profile)
    FileUtils.mkdir_p(profile_dir)
    history_path = profile_dir.join("History")
    db = SQLite3::Database.new(history_path.to_s)
    db.execute_batch(sql)
    db.close
    history_path
  end

  def build_reader(profiles: ["Default"])
    described_class.new(user_data_dir: user_data_dir, profiles: profiles)
  end

  describe "#read" do
    it "returns all visits from the Default profile when since: is nil" do
      visits = build_reader.read(since: nil)

      expect(visits.length).to eq(2)
      expect(visits.map(&:browser).uniq).to eq(["chrome"])

      first = visits.find { |v| v.url == "https://example.com/c1" }
      expect(first.title).to eq("Chrome One")
      expect(first.visit_count).to eq(5)
      expect(first.visited_at).to eq(Time.utc(2026, 5, 14, 12, 0, 0))

      second = visits.find { |v| v.url == "https://example.com/c2" }
      expect(second.title).to eq("Chrome Two")
      expect(second.visit_count).to eq(2)
      expect(second.visited_at).to eq(Time.utc(2026, 5, 15, 9, 0, 0))
    end

    it "filters visits by since:" do
      visits = build_reader.read(since: Time.utc(2026, 5, 15, 0, 0, 0))

      urls = visits.map(&:url)
      expect(urls).to contain_exactly("https://example.com/c2")
    end

    it "aggregates visits across multiple profiles and prefixes source_id with the profile name" do
      profile1_sql = <<~SQL
        CREATE TABLE urls (
          id INTEGER PRIMARY KEY,
          url TEXT NOT NULL,
          title TEXT,
          visit_count INTEGER
        );
        CREATE TABLE visits (
          id INTEGER PRIMARY KEY,
          url INTEGER NOT NULL,
          visit_time INTEGER NOT NULL
        );

        INSERT INTO urls (id, url, title, visit_count) VALUES
          (20, 'https://example.com/p1', 'Profile1 Page', 9);

        -- 2026-05-15 06:00:00 UTC in WebKit microseconds
        INSERT INTO visits (id, url, visit_time) VALUES
          (200, 20, 13423298400000000);
      SQL
      create_profile_history("Profile 1", profile1_sql)

      visits = build_reader(profiles: ["Default", "Profile 1"]).read

      expect(visits.map(&:source_id)).to eq(
        ["Default:100", "Default:101", "Profile 1:200"]
      )
      expect(visits.map(&:url)).to eq(
        [
          "https://example.com/c1",
          "https://example.com/c2",
          "https://example.com/p1"
        ]
      )
    end

    it "silently skips profiles whose directory does not exist" do
      reader = build_reader(profiles: ["Default", "NonExistent"])

      expect { reader.read }.not_to raise_error

      visits = reader.read
      expect(visits.length).to eq(2)
      expect(visits.map(&:url)).to contain_exactly(
        "https://example.com/c1",
        "https://example.com/c2"
      )
    end

    it "uses '<profile>:<visits.id>' as source_id" do
      visits = build_reader.read

      expect(visits.map(&:source_id)).to contain_exactly("Default:100", "Default:101")
    end

    it "does not modify the original History file" do
      history_path = tmpdir.join("Default", "History")
      original_mtime = history_path.mtime
      original_size = history_path.size

      build_reader.read

      expect(history_path.mtime).to eq(original_mtime)
      expect(history_path.size).to eq(original_size)
    end
  end
end
