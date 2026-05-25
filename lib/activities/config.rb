# frozen_string_literal: true

require "pathname"
require "yaml"
require "activities"

module Activities
  Config = Data.define(:vault_path, :code_root, :data_dir, :browser, :bluesky, :scrapbox) do
    DEFAULT_BROWSER = {
      "safari" => { "history_path" => "~/Library/Safari/History.db" },
      "chrome" => {
        "user_data_dir" => "~/Library/Application Support/Google/Chrome",
        "profiles" => ["Default"]
      },
      "firefox" => {
        "profiles_dir" => "~/Library/Application Support/Firefox/Profiles",
        "profile_path" => nil
      },
      "blocklist" => []
    }.freeze

    DEFAULT_BLUESKY = {
      "tempest_repo" => "~/ghq/github.com/asonas/tempest",
      "handle" => nil,
      "page_size" => 100,
      "backfill_window_days" => 7
    }.freeze

    DEFAULT_SCRAPBOX = {
      "project" => nil,
      "page_size" => 100,
      "backfill_window_days" => 7
    }.freeze

    def self.load(path)
      raw = YAML.safe_load_file(path, permitted_classes: [Symbol]) || {}
      vault_path = Pathname.new(File.expand_path(raw.fetch("vault_path")))
      code_root = Pathname.new(File.expand_path(raw["code_root"] || Activities::ROOT.to_s))
      data_dir = Pathname.new(File.expand_path(raw["data_dir"] || code_root.join("data").to_s))
      browser = DEFAULT_BROWSER.merge(raw["browser"] || {})
      bluesky = DEFAULT_BLUESKY.merge(raw["bluesky"] || {})
      scrapbox = DEFAULT_SCRAPBOX.merge(raw["scrapbox"] || {})
      new(
        vault_path: vault_path,
        code_root: code_root,
        data_dir: data_dir,
        browser: browser,
        bluesky: bluesky,
        scrapbox: scrapbox
      )
    end
  end
end
