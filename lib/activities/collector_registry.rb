# frozen_string_literal: true

require "pathname"
require "activities/bluesky_runner"
require "activities/browser_readers/safari"
require "activities/browser_readers/chrome"
require "activities/browser_readers/firefox"
require "collectors/claude_code"
require "collectors/github"
require "collectors/browser"
require "collectors/bluesky"
require "collectors/scrapbox"

module Activities
  module CollectorRegistry
    module_function

    def build(config)
      cache_root = config.code_root.join(".cache")
      state_root = config.code_root.join(".state")

      {
        "claude_code" => -> { Collectors::ClaudeCode.new(cache_root: cache_root, state_root: state_root) },
        "github" => lambda {
          token = ENV.fetch("GITHUB_TOKEN") { `gh auth token`.strip }
          Collectors::GitHub.new(
            cache_root: cache_root,
            state_root: state_root,
            user: ENV.fetch("GITHUB_USER", "asonas"),
            token: token
          )
        },
        "browser" => lambda {
          bc = config.browser
          safari = Activities::BrowserReaders::Safari.new(
            history_path: Pathname.new(File.expand_path(bc.dig("safari", "history_path")))
          )
          chrome = Activities::BrowserReaders::Chrome.new(
            user_data_dir: Pathname.new(File.expand_path(bc.dig("chrome", "user_data_dir"))),
            profiles: bc.dig("chrome", "profiles") || ["Default"]
          )
          firefox_profile_path = bc.dig("firefox", "profile_path")
          firefox = Activities::BrowserReaders::Firefox.new(
            profiles_dir: Pathname.new(File.expand_path(bc.dig("firefox", "profiles_dir"))),
            profile_path: firefox_profile_path && Pathname.new(File.expand_path(firefox_profile_path))
          )
          Collectors::Browser.new(
            cache_root: cache_root,
            state_root: state_root,
            data_dir: config.data_dir,
            readers: { safari: safari, chrome: chrome, firefox: firefox },
            blocklist: bc["blocklist"] || []
          )
        },
        "bluesky" => lambda {
          bs = config.bluesky
          runner = Activities::BlueskyRunner.new(
            tempest_repo: File.expand_path(bs.fetch("tempest_repo")),
            handle: bs["handle"]
          )
          Collectors::Bluesky.new(
            cache_root: cache_root,
            state_root: state_root,
            runner: runner,
            backfill_window_days: bs.fetch("backfill_window_days", 7),
            page_size: bs.fetch("page_size", 100)
          )
        },
        "scrapbox" => lambda {
          sc = config.scrapbox
          Collectors::Scrapbox.new(
            cache_root: cache_root,
            state_root: state_root,
            project: sc.fetch("project"),
            backfill_window_days: sc.fetch("backfill_window_days", 7),
            page_size: sc.fetch("page_size", 100)
          )
        }
      }
    end
  end
end
