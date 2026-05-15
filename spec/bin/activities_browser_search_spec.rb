# frozen_string_literal: true

require "open3"
require "activities/browser_db"
require "activities/visit"

RSpec.describe "bin/activities-browser-search" do
  def run_cli(*args, config:)
    bin = File.expand_path("../../bin/activities-browser-search", __dir__)
    Open3.capture3("mise", "exec", "--", "ruby", bin, *args, "--config", config.to_s)
  end

  def write_config(dir, data_dir:)
    config_path = dir.join("config.yml")
    config_path.write(<<~YAML)
      vault_path: "#{dir.join('vault')}"
      code_root: "#{dir.join('code')}"
      data_dir: "#{data_dir}"
    YAML
    config_path
  end

  def bootstrap_db(data_dir, visits)
    data_dir.mkpath
    db = Activities::BrowserDB.new(data_dir.join("browser.db"))
    db.bootstrap!
    visits.each { |v| db.upsert(v) }
    db.close
  end

  it "prints a matching result in the documented format" do
    with_tmpdir do |dir|
      data_dir = dir.join("data")
      visit = Activities::Visit.new(
        browser: "safari",
        url: "https://www.ruby-lang.org/",
        title: "Ruby Lang",
        visited_at: Time.iso8601("2026-05-15T10:30:00+09:00"),
        visit_count: 1,
        source_id: "1"
      )
      bootstrap_db(data_dir, [visit])
      config = write_config(dir, data_dir: data_dir)

      stdout, _stderr, status = run_cli("ruby", config: config)

      expect(status).to be_success
      expect(stdout).to include("2026-05-15 10:30  Ruby Lang  https://www.ruby-lang.org/")
    end
  end

  it "restricts output count with --limit" do
    with_tmpdir do |dir|
      data_dir = dir.join("data")
      visits = [
        Activities::Visit.new(
          browser: "safari",
          url: "https://www.ruby-lang.org/",
          title: "Ruby Lang",
          visited_at: Time.iso8601("2026-05-15T10:30:00+09:00"),
          visit_count: 1,
          source_id: "1"
        ),
        Activities::Visit.new(
          browser: "safari",
          url: "https://rubyonrails.org/",
          title: "Ruby on Rails",
          visited_at: Time.iso8601("2026-05-15T11:00:00+09:00"),
          visit_count: 1,
          source_id: "2"
        )
      ]
      bootstrap_db(data_dir, visits)
      config = write_config(dir, data_dir: data_dir)

      stdout, _stderr, status = run_cli("ruby", "--limit", "1", config: config)

      expect(status).to be_success
      expect(stdout.lines.count).to eq(1)
    end
  end

  it "filters out earlier visits with --since" do
    with_tmpdir do |dir|
      data_dir = dir.join("data")
      visits = [
        Activities::Visit.new(
          browser: "safari",
          url: "https://www.ruby-lang.org/older",
          title: "Ruby Older",
          visited_at: Time.iso8601("2026-05-14T10:00:00+09:00"),
          visit_count: 1,
          source_id: "1"
        ),
        Activities::Visit.new(
          browser: "safari",
          url: "https://www.ruby-lang.org/newer",
          title: "Ruby Newer",
          visited_at: Time.iso8601("2026-05-15T10:00:00+09:00"),
          visit_count: 1,
          source_id: "2"
        )
      ]
      bootstrap_db(data_dir, visits)
      config = write_config(dir, data_dir: data_dir)

      stdout, _stderr, status = run_cli("ruby", "--since", "2026-05-15", config: config)

      expect(status).to be_success
      expect(stdout).to include("Ruby Newer")
      expect(stdout).not_to include("Ruby Older")
    end
  end

  it "exits non-zero with an error when browser.db is missing" do
    with_tmpdir do |dir|
      data_dir = dir.join("nonexistent")
      config = write_config(dir, data_dir: data_dir)

      _stdout, stderr, status = run_cli("ruby", config: config)

      expect(status).not_to be_success
      expect(stderr).to include("error: browser.db not found")
    end
  end

  it "falls back to URL host when title is nil" do
    with_tmpdir do |dir|
      data_dir = dir.join("data")
      visit = Activities::Visit.new(
        browser: "safari",
        url: "https://example.com/foo",
        title: nil,
        visited_at: Time.iso8601("2026-05-15T10:30:00+09:00"),
        visit_count: 1,
        source_id: "1"
      )
      bootstrap_db(data_dir, [visit])
      config = write_config(dir, data_dir: data_dir)

      stdout, _stderr, status = run_cli("example", config: config)

      expect(status).to be_success
      expect(stdout).to include("example.com")
    end
  end
end
