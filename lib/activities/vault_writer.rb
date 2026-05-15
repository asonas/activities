# frozen_string_literal: true

require "pathname"
require "date"
require "time"
require "fileutils"
require "yaml"
require "activities/frontmatter"

module Activities
  class VaultWriter
    SECTION_ORDER = %w[calendar github claude_code browser mac_av healthkit].freeze

    DAY_ABBR = %w[sun mon tue wed thu fri sat].freeze

    def initialize(vault_root:)
      @vault_root = Pathname.new(vault_root)
    end

    def upsert_section(date:, source:, body:, now: Time.now)
      file = file_for(date)
      doc = file.exist? ? Frontmatter.parse(file.read) : scaffold(date)
      fm = doc.frontmatter.dup
      fm["sources_updated"] ||= {}
      fm["sources_updated"][source] = now.iso8601
      new_body = replace_or_append_section(doc.body, source, body)
      file.parent.mkpath
      file.write(Frontmatter.render(fm, new_body))
    end

    private

    def file_for(date)
      @vault_root.join("#{date.strftime('%Y-%m-%d')}.md")
    end

    def scaffold(date)
      prev = (date - 1).strftime("%Y-%m-%d")
      nxt = (date + 1).strftime("%Y-%m-%d")
      fm = {
        "type" => "activity",
        "date" => date,
        "day" => DAY_ABBR[date.wday],
        "sources_updated" => {},
        "tags" => ["activity"]
      }
      body = "[[daily/#{date.strftime('%Y-%m-%d')}]] | [[activities/#{prev}|前日]] | [[activities/#{nxt}|翌日]]\n\n"
      Frontmatter::Parsed.new(frontmatter: fm, body: body)
    end

    def replace_or_append_section(body, source, content)
      begin_marker = "<!-- BEGIN: #{source} -->"
      end_marker = "<!-- END: #{source} -->"
      new_block = "#{begin_marker}\n#{content.chomp}\n#{end_marker}"

      if body.include?(begin_marker) && body.include?(end_marker)
        pattern = /#{Regexp.escape(begin_marker)}.*?#{Regexp.escape(end_marker)}/m
        body.sub(pattern, new_block)
      else
        suffix = body.end_with?("\n\n") ? "" : body.end_with?("\n") ? "\n" : "\n\n"
        "#{body}#{suffix}#{new_block}\n"
      end
    end
  end
end
