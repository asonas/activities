# frozen_string_literal: true

require "fileutils"
require "pathname"
require "sqlite3"
require "tmpdir"

require "activities/time_normalizer"
require "activities/visit"

module Activities
  module BrowserReaders
    # Reads Firefox's places.sqlite (PRTime: Unix epoch microseconds) and
    # emits Activities::Visit value objects.
    #
    # Firefox stores history under
    # ~/Library/Application Support/Firefox/Profiles/<id>.default*/places.sqlite.
    # Unlike Safari/Chrome, Firefox keeps one row per URL in moz_places with an
    # aggregated visit_count and only the last_visit_date — we emit one Visit
    # per row using last_visit_date as visited_at.
    #
    # Opening places.sqlite in place while Firefox is running causes "database
    # is locked" errors, so this reader always works against a snapshot copy.
    class Firefox
      QUERY = <<~SQL
        SELECT id, url, title, visit_count, last_visit_date
        FROM moz_places
        WHERE last_visit_date IS NOT NULL AND last_visit_date > 0
        ORDER BY last_visit_date ASC
      SQL

      BROWSER = "firefox"

      def initialize(profiles_dir:, profile_path: nil)
        @profiles_dir = Pathname.new(profiles_dir.to_s)
        @profile_path = profile_path.nil? ? nil : Pathname.new(profile_path.to_s)
      end

      # Returns Array<Activities::Visit>.
      #
      # When +since+ is nil, all visits are returned. When +since+ is a Time,
      # only visits with +visited_at >= since+ are returned. Filtering is done
      # in Ruby after PRTime conversion to keep the SQL simple.
      def read(since: nil)
        places_path = resolve_places_path
        return [] if places_path.nil?
        return [] unless places_path.exist?

        Dir.mktmpdir("activities-firefox-") do |tmpdir|
          snapshot = File.join(tmpdir, "places.sqlite")
          FileUtils.cp(places_path.to_s, snapshot)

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

      def resolve_places_path
        return @profile_path unless @profile_path.nil?
        return nil unless @profiles_dir.exist?

        candidates = Pathname.glob(@profiles_dir.join("*.default*")).select do |dir|
          dir.directory? && dir.join("places.sqlite").exist?
        end
        return nil if candidates.empty?

        candidates
          .map { |dir| dir.join("places.sqlite") }
          .max_by { |places| places.mtime }
      end

      def row_to_visit(row)
        id, url, title, visit_count, last_visit_date = row
        visited_at = TimeNormalizer.prtime(last_visit_date)
        return nil if visited_at.nil?

        Visit.new(
          browser: BROWSER,
          url: url,
          title: title,
          visited_at: visited_at,
          visit_count: visit_count,
          source_id: id.to_s
        )
      end
    end
  end
end
