# frozen_string_literal: true

require "activities/section_renderers/base"

module Activities
  module SectionRenderers
    class GitHub < Base
      def render(events)
        return "## GitHub\n\n_イベントなし_\n" if events.empty?

        lines = ["## GitHub", ""]
        events.sort_by(&:ts).each do |e|
          lines << format_event(e)
        end
        "#{lines.join("\n")}\n"
      end

      private

      def format_event(e)
        repo = e.attrs.fetch("repo")
        time = hm(e.ts)
        case e.kind
        when "pr.opened"
          "- #{time} [[#{repo}]] PR [##{e.attrs.fetch('number')}](#{e.url}) opened: \"#{e.title}\""
        when "pr.closed"
          merged = e.attrs["merged"] ? "merged" : "closed"
          "- #{time} [[#{repo}]] PR [##{e.attrs.fetch('number')}](#{e.url}) #{merged}: \"#{e.title}\""
        when "pr.reviewed"
          "- #{time} [[#{repo}]] PR [##{e.attrs.fetch('number')}](#{e.url}) reviewed (#{e.attrs.fetch('state')})"
        when "issue.opened"
          "- #{time} [[#{repo}]] issue [##{e.attrs.fetch('number')}](#{e.url}) opened: \"#{e.title}\""
        when "issue.commented"
          "- #{time} [[#{repo}]] commented on [##{e.attrs.fetch('number')}](#{e.url})"
        when "push"
          branch = e.attrs.fetch("ref").sub(%r{\Arefs/heads/}, "")
          commits = e.attrs.fetch("commits")
          "- #{time} [[#{repo}]] pushed #{commits} commits to `#{branch}`"
        else
          "- #{time} [[#{repo}]] #{e.kind}"
        end
      end
    end
  end
end
