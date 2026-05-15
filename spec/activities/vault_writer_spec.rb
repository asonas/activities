# frozen_string_literal: true

require "activities/vault_writer"

RSpec.describe Activities::VaultWriter do
  let(:date) { Date.new(2026, 5, 15) }

  it "creates the file with frontmatter and scaffold links when missing" do
    with_tmpdir do |vault_root|
      writer = described_class.new(vault_root: vault_root)
      writer.upsert_section(date: date, source: "github", body: "## GitHub\n\n- item\n", now: Time.parse("2026-05-15T17:45:00+09:00"))

      file = vault_root.join("2026-05-15.md")
      expect(file).to exist
      content = file.read

      expect(content).to include("type: activity")
      expect(content).to include("date: 2026-05-15")
      expect(content).to include("day: fri")
      expect(content).to include("[[daily/2026-05-15]]")
      expect(content).to include("[[activities/2026-05-14|前日]]")
      expect(content).to include("[[activities/2026-05-16|翌日]]")
      expect(content).to include("<!-- BEGIN: github -->\n## GitHub\n\n- item\n<!-- END: github -->")
      expect(content).to include("github: '2026-05-15T17:45:00+09:00'")
    end
  end
end
