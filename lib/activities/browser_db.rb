# frozen_string_literal: true

require "fileutils"
require "pathname"
require "sqlite3"
require "time"

require "activities/visit"

module Activities
  # Manages the SQLite database that stores browser visit history.
  #
  # Responsibilities:
  # - Create the schema (visits + visits_fts) on demand via #bootstrap!
  # - UPSERT visits keyed by (browser, source_id)
  # - Provide FTS5 full-text search over URL and title
  #
  # The database is intended to live outside the Obsidian vault
  # (e.g. ~/workspace/activities/data/browser.db) and acts as the
  # authoritative store for all visits; the daily JSONL files are
  # rendering inputs derived from the same Visit stream.
  class BrowserDB
    class FTS5NotAvailable < StandardError; end

    SCHEMA_STATEMENTS = [
      <<~SQL,
        CREATE TABLE IF NOT EXISTS visits (
          id           INTEGER PRIMARY KEY AUTOINCREMENT,
          browser      TEXT NOT NULL,
          url          TEXT NOT NULL,
          title        TEXT,
          visited_at   TEXT NOT NULL,
          visit_count  INTEGER,
          source_id    TEXT,
          UNIQUE(browser, source_id)
        )
      SQL
      <<~SQL,
        CREATE INDEX IF NOT EXISTS idx_visits_visited_at ON visits(visited_at)
      SQL
      <<~SQL,
        CREATE VIRTUAL TABLE IF NOT EXISTS visits_fts USING fts5(
          url, title, content='visits', content_rowid='id'
        )
      SQL
      <<~SQL,
        CREATE TRIGGER IF NOT EXISTS visits_ai AFTER INSERT ON visits BEGIN
          INSERT INTO visits_fts(rowid, url, title) VALUES (new.id, new.url, new.title);
        END
      SQL
      <<~SQL,
        CREATE TRIGGER IF NOT EXISTS visits_ad AFTER DELETE ON visits BEGIN
          INSERT INTO visits_fts(visits_fts, rowid, url, title) VALUES('delete', old.id, old.url, old.title);
        END
      SQL
      <<~SQL,
        CREATE TRIGGER IF NOT EXISTS visits_au AFTER UPDATE ON visits BEGIN
          INSERT INTO visits_fts(visits_fts, rowid, url, title) VALUES('delete', old.id, old.url, old.title);
          INSERT INTO visits_fts(rowid, url, title) VALUES (new.id, new.url, new.title);
        END
      SQL
    ].freeze

    UPSERT_SQL = <<~SQL
      INSERT INTO visits (browser, url, title, visited_at, visit_count, source_id)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(browser, source_id) DO UPDATE SET
        url = excluded.url,
        title = excluded.title,
        visited_at = excluded.visited_at,
        visit_count = excluded.visit_count
    SQL

    def initialize(path)
      @path = Pathname.new(path.to_s)
    end

    def bootstrap!
      FileUtils.mkdir_p(@path.dirname)
      raise FTS5NotAvailable, "SQLite build does not support FTS5" unless fts5_available?

      SCHEMA_STATEMENTS.each { |sql| connection.execute(sql) }
    end

    def upsert(visit)
      connection.execute(
        UPSERT_SQL,
        [
          visit.browser,
          visit.url,
          visit.title,
          visit.visited_at.iso8601,
          visit.visit_count,
          visit.source_id
        ]
      )
    end

    def search(query, limit: 20, since: nil)
      sql = +<<~SQL
        SELECT v.browser, v.url, v.title, v.visited_at, v.visit_count, v.source_id
        FROM visits_fts
        JOIN visits v ON v.id = visits_fts.rowid
        WHERE visits_fts MATCH ?
      SQL
      params = [fts_match_expression(query)]

      if since
        sql << "AND v.visited_at >= ?\n"
        params << since.iso8601
      end

      sql << "ORDER BY rank\nLIMIT ?"
      params << limit

      connection.execute(sql, params).map { |row| row_to_visit(row) }
    end

    def close
      @connection&.close
      @connection = nil
    end

    private

    def connection
      @connection ||= SQLite3::Database.new(@path.to_s)
    end

    def fts5_available?
      probe = SQLite3::Database.new(":memory:")
      probe.execute("CREATE VIRTUAL TABLE _probe USING fts5(x)")
      true
    rescue SQLite3::SQLException
      false
    ensure
      probe&.close
    end

    # FTS5 treats characters like '-' and '/' as token delimiters, so a raw
    # query containing them is parsed as multiple bare tokens and triggers a
    # "no such column" error. We quote each whitespace-separated term as an
    # FTS5 string so substring matching against URLs containing punctuation
    # still works.
    def fts_match_expression(query)
      query
        .to_s
        .strip
        .split(/\s+/)
        .reject(&:empty?)
        .map { |term| %("#{term.gsub('"', '""')}") }
        .join(" ")
    end

    def row_to_visit(row)
      Visit.new(
        browser: row[0],
        url: row[1],
        title: row[2],
        visited_at: Time.iso8601(row[3]),
        visit_count: row[4],
        source_id: row[5]
      )
    end
  end
end
