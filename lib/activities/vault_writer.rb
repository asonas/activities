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

    # legacy names the section this one replaces: the same source written
    # before sections carried a machine name.
    def upsert_section(date:, source:, body:, now: Time.now, legacy: nil)
      file = file_for(date)
      doc = file.exist? ? Frontmatter.parse(file.read) : scaffold(date)
      fm = doc.frontmatter.dup
      fm["sources_updated"] ||= {}
      current = doc.body
      if legacy && !section?(current, source) && section?(current, legacy)
        current = current.sub(section_pattern(legacy)) { "<!-- BEGIN: #{source} -->\n<!-- END: #{source} -->" }
        fm["sources_updated"].delete(legacy)
      end
      fm["sources_updated"][source] = now.iso8601
      new_body = replace_or_append_section(current, source, body)
      file.parent.mkpath
      # Obsidian Sync may upload the file at any moment; never let it see half
      # a write. Sync skips dot files, so the temporary file stays local.
      tmp = file.dirname.join(".#{file.basename}.tmp.#{Process.pid}")
      begin
        tmp.write(Frontmatter.render(fm, new_body))
        File.rename(tmp, file)
      ensure
        tmp.delete if tmp.exist?
      end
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

    def section?(body, source)
      body.include?("<!-- BEGIN: #{source} -->") && body.include?("<!-- END: #{source} -->")
    end

    def section_pattern(source)
      /#{Regexp.escape("<!-- BEGIN: #{source} -->")}.*?#{Regexp.escape("<!-- END: #{source} -->")}/m
    end

    def replace_or_append_section(body, source, content)
      new_block = "<!-- BEGIN: #{source} -->\n#{content.chomp}\n<!-- END: #{source} -->"

      if section?(body, source)
        body.sub(section_pattern(source)) { new_block }
      else
        suffix = body.end_with?("\n\n") ? "" : body.end_with?("\n") ? "\n" : "\n\n"
        "#{body}#{suffix}#{new_block}\n"
      end
    end
  end
end
