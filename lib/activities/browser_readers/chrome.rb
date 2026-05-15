# frozen_string_literal: true

require "fileutils"
require "pathname"
require "sqlite3"
require "tmpdir"

require "activities/time_normalizer"
require "activities/visit"

module Activities
  module BrowserReaders
    # Reads Chrome's per-profile History (WebKit epoch microseconds) and emits
    # Activities::Visit value objects.
    #
    # Chrome stores history under
    # ~/Library/Application Support/Google/Chrome/<profile>/History.
    # Opening it in place while Chrome is running causes "database is locked"
    # errors, so this reader always works against a snapshot copy.
    class Chrome
      QUERY = <<~SQL
        SELECT v.id AS visit_id, u.url, u.title, u.visit_count, v.visit_time
        FROM visits v
        JOIN urls u ON u.id = v.url
        ORDER BY v.visit_time ASC
      SQL

      BROWSER = "chrome"
      DEFAULT_PROFILES = ["Default"].freeze

      def initialize(user_data_dir:, profiles: DEFAULT_PROFILES)
        @user_data_dir = Pathname.new(user_data_dir.to_s)
        @profiles = profiles
      end

      # Returns Array<Activities::Visit>.
      #
      # When +since+ is nil, all visits are returned. When +since+ is a Time,
      # only visits with +visited_at >= since+ are returned. Filtering is done
      # in Ruby after WebKit-epoch conversion to keep the SQL simple.
      #
      # Profiles whose History file is missing are silently skipped.
      def read(since: nil)
        @profiles.each_with_object([]) do |profile, acc|
          history_path = @user_data_dir.join(profile, "History")
          next unless history_path.exist?

          acc.concat(read_profile(profile, history_path, since))
        end
      end

      private

      def read_profile(profile, history_path, since)
        Dir.mktmpdir("activities-chrome-") do |tmpdir|
          snapshot = File.join(tmpdir, "History")
          FileUtils.cp(history_path.to_s, snapshot)

          db = SQLite3::Database.new(snapshot, readonly: true)
          begin
            rows = db.execute(QUERY)
            rows.each_with_object([]) do |row, acc|
              visit = row_to_visit(profile, row)
              next if visit.nil?
              next if since && visit.visited_at < since

              acc << visit
            end
          ensure
            db.close
          end
        end
      end

      def row_to_visit(profile, row)
        visit_id, url, title, visit_count, visit_time = row
        visited_at = TimeNormalizer.webkit(visit_time)
        return nil if visited_at.nil?

        Visit.new(
          browser: BROWSER,
          url: url,
          title: title,
          visited_at: visited_at,
          visit_count: visit_count,
          source_id: "#{profile}:#{visit_id}"
        )
      end
    end
  end
end
