# frozen_string_literal: true

require "activities/sync_state"

RSpec.describe Activities::SyncState do
  it "returns an empty hash when the file does not exist" do
    with_tmpdir do |dir|
      state = described_class.new(dir.join("github.yml"))
      expect(state.read).to eq({})
    end
  end

  it "round-trips through write/read" do
    with_tmpdir do |dir|
      state = described_class.new(dir.join("github.yml"))
      state.write("last_event_id" => "12345", "last_run_at" => "2026-05-15T10:00:00+09:00")
      expect(state.read).to eq(
        "last_event_id" => "12345",
        "last_run_at" => "2026-05-15T10:00:00+09:00"
      )
    end
  end

  it "writes atomically via temp file + rename" do
    with_tmpdir do |dir|
      path = dir.join("github.yml")
      path.write("last_event_id: old\n")
      state = described_class.new(path)
      state.write("last_event_id" => "new")
      # No leftover temp files
      expect(dir.children.map(&:basename).map(&:to_s)).to eq(["github.yml"])
      expect(YAML.safe_load_file(path)).to eq("last_event_id" => "new")
    end
  end
end
