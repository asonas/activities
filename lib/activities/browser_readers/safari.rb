# frozen_string_literal: true

require "fileutils"
require "pathname"
require "sqlite3"
require "tmpdir"

require "activities/time_normalizer"
require "activities/visit"

module Activities
  module BrowserReaders
    # Reads Safari's History.db (Cocoa epoch timestamps) and emits
    # Activities::Visit value objects.
    #
    # Safari keeps History.db under ~/Library/Safari/. Opening it in place
    # while Safari is running causes "database is locked" errors and can
    # corrupt WAL files, so this reader always works against a snapshot copy.
    class Safari
      QUERY = <<~SQL
        SELECT hi.id AS item_id, hv.id AS visit_id, hi.url, hi.visit_count, hv.title, hv.visit_time
        FROM history_visits hv
        JOIN history_items hi ON hi.id = hv.history_item
        ORDER BY hv.visit_time ASC
      SQL

      BROWSER = "safari"

      def initialize(history_path:)
        @history_path = Pathname.new(history_path.to_s)
      end

      # Returns Array<Activities::Visit>.
      #
      # When +since+ is nil, all visits are returned. When +since+ is a Time,
      # only visits with +visited_at >= since+ are returned. Filtering is done
      # in Ruby after Cocoa-epoch conversion to keep the SQL simple.
      def read(since: nil)
        return [] unless @history_path.exist?

        Dir.mktmpdir("activities-safari-") do |tmpdir|
          snapshot = File.join(tmpdir, "History.db")
          FileUtils.cp(@history_path.to_s, snapshot)

          db = SQLite3::Database.new(snapshot, readonly: true)
          begin
            rows = db.execute(QUERY)
            rows.each_with_object([]) do |row, acc|
              visit = row_to_visit(row)
              next if visit.nil?
              next if since && visit.visited_at < since

              acc << visit
            end
          ensure
            db.close
          end
        end
      end

      private

      def row_to_visit(row)
        _item_id, visit_id, url, visit_count, title, visit_time = row
        visited_at = TimeNormalizer.cocoa(visit_time)
        return nil if visited_at.nil?

        Visit.new(
          browser: BROWSER,
          url: url,
          title: title,
          visited_at: visited_at,
          visit_count: visit_count,
          source_id: visit_id.to_s
        )
      end
    end
  end
end
