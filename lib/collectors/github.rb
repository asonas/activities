# frozen_string_literal: true

require "octokit"
require "collectors/base"

module Collectors
  class GitHub < Base
    def initialize(cache_root:, state_root:, user:, token:)
      super(cache_root: cache_root, state_root: state_root)
      @user = user
      @client = Octokit::Client.new(access_token: token, auto_paginate: false)
    end

    def source
      "github"
    end

    def run(now: Time.now)
      today = now.getlocal.strftime("%Y-%m-%d")
      last_id = state.read["last_event_id"]
      new_events = []
      highest_id = last_id

      raw_events = @client.user_events(@user, per_page: 100)
      raw_events.each do |re|
        id = re[:id].to_s
        break if last_id && id.to_i <= last_id.to_i

        highest_id = id if highest_id.nil? || id.to_i > highest_id.to_i

        ts = re[:created_at].to_time
        next unless ts.getlocal.strftime("%Y-%m-%d") == today

        event = convert(re)
        new_events << event if event
      end

      append_events(new_events)
      state.update do |s|
        s["last_event_id"] = highest_id if highest_id
        s["last_run_at"] = now.iso8601
      end
    end

    private

    def convert(re)
      type = re[:type]
      repo = re[:repo][:name]
      payload = re[:payload]
      ts = re[:created_at].to_time
      base_id = "github:event:#{re[:id]}"

      case type
      when "PullRequestEvent"
        action = payload[:action]
        kind = action == "closed" ? "pr.closed" : "pr.opened"
        return nil unless %w[opened closed].include?(action)

        pr = payload[:pull_request]
        Activities::Event.new(
          id: base_id, source: source, kind: kind, ts: ts,
          title: pr[:title], url: pr[:html_url],
          attrs: { "repo" => repo, "number" => payload[:number], "merged" => pr[:merged] }.compact
        )
      when "PullRequestReviewEvent"
        review = payload[:review]
        pr = payload[:pull_request]
        Activities::Event.new(
          id: base_id, source: source, kind: "pr.reviewed", ts: ts,
          title: pr[:title], url: pr[:html_url],
          attrs: { "repo" => repo, "number" => pr[:number], "state" => review[:state] }
        )
      when "IssuesEvent"
        return nil unless payload[:action] == "opened"

        issue = payload[:issue]
        Activities::Event.new(
          id: base_id, source: source, kind: "issue.opened", ts: ts,
          title: issue[:title], url: issue[:html_url],
          attrs: { "repo" => repo, "number" => issue[:number] }
        )
      when "IssueCommentEvent"
        issue = payload[:issue]
        Activities::Event.new(
          id: base_id, source: source, kind: "issue.commented", ts: ts,
          title: issue[:title], url: issue[:html_url],
          attrs: { "repo" => repo, "number" => issue[:number] }
        )
      when "PushEvent"
        Activities::Event.new(
          id: base_id, source: source, kind: "push", ts: ts,
          title: nil, url: nil,
          attrs: { "repo" => repo, "ref" => payload[:ref], "commits" => Array(payload[:commits]).size }
        )
      end
    end
  end
end
