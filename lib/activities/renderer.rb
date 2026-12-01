# frozen_string_literal: true

require "pathname"
require "activities/event"
require "activities/vault_writer"
require "activities/host"
require "activities/section_renderers/github"
require "activities/section_renderers/claude_code"
require "activities/section_renderers/browser"
require "activities/section_renderers/calendar"
require "activities/section_renderers/bluesky"
require "activities/section_renderers/scrapbox"

module Activities
  class Renderer
    SECTION_RENDERERS = {
      "calendar" => SectionRenderers::Calendar,
      "github" => SectionRenderers::GitHub,
      "claude_code" => SectionRenderers::ClaudeCode,
      "browser" => SectionRenderers::Browser,
      "bluesky" => SectionRenderers::Bluesky,
      "scrapbox" => SectionRenderers::Scrapbox
    }.freeze

    # Sources read from this machine only. Each machine writes its own
    # section, so machines sharing the vault do not replace each other's.
    LOCAL_SOURCES = %w[claude_code browser].freeze

    def initialize(cache_root:, vault_root:, host: Host.name)
      @cache_root = Pathname.new(cache_root)
      @vault_writer = VaultWriter.new(vault_root: vault_root)
      @host = host
    end

    def render(date:, sources: SECTION_RENDERERS.keys, now: Time.now)
      sources.each do |source|
        klass = SECTION_RENDERERS.fetch(source) { raise ArgumentError, "unknown source: #{source}" }
        events = load_events(source, date)
        body = klass.new.render(events)
        if LOCAL_SOURCES.include?(source)
          body = body.sub(/\A(## .+)$/) { "#{Regexp.last_match(1)} (#{@host})" }
          @vault_writer.upsert_section(date: date, source: "#{source}@#{@host}", body: body, now: now,
                                       legacy: source)
        else
          @vault_writer.upsert_section(date: date, source: source, body: body, now: now)
        end
      end
    end

    private

    def load_events(source, date)
      file = @cache_root.join(source, "#{date.strftime('%Y-%m-%d')}.jsonl")
      return [] unless file.exist?

      seen = {}
      file.each_line do |line|
        next if line.strip.empty?

        ev = Event.from_jsonl(line)
        seen[ev.id] = ev
      end
      seen.values
    end
  end
end
