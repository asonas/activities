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

  it "replaces only the targeted section, leaving other sections untouched" do
    with_tmpdir do |vault_root|
      writer = described_class.new(vault_root: vault_root)
      writer.upsert_section(date: date, source: "github", body: "## GitHub\n\n- v1\n", now: Time.parse("2026-05-15T10:00:00+09:00"))
      writer.upsert_section(date: date, source: "claude_code", body: "## Claude Code\n\n- session\n", now: Time.parse("2026-05-15T11:00:00+09:00"))
      writer.upsert_section(date: date, source: "github", body: "## GitHub\n\n- v2\n", now: Time.parse("2026-05-15T12:00:00+09:00"))

      content = vault_root.join("2026-05-15.md").read
      expect(content).to include("- v2")
      expect(content).not_to include("- v1")
      expect(content).to include("<!-- BEGIN: claude_code -->\n## Claude Code\n\n- session\n<!-- END: claude_code -->")
    end
  end

  it "preserves user-written content outside markers" do
    with_tmpdir do |vault_root|
      file = vault_root.join("2026-05-15.md")
      file.parent.mkpath
      file.write(<<~MD)
        ---
        type: activity
        date: 2026-05-15
        day: fri
        sources_updated: {}
        tags:
        - activity
        ---

        [[daily/2026-05-15]]

        ## My personal note

        free-form text the user typed

        <!-- BEGIN: github -->
        old
        <!-- END: github -->
      MD

      writer = described_class.new(vault_root: vault_root)
      writer.upsert_section(date: date, source: "github", body: "## GitHub\n\n- new\n", now: Time.parse("2026-05-15T13:00:00+09:00"))

      content = file.read
      expect(content).to include("## My personal note")
      expect(content).to include("free-form text the user typed")
      expect(content).to include("- new")
      expect(content).not_to include("old\n<!-- END: github -->")
    end
  end
end
