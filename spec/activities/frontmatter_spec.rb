# frozen_string_literal: true

require "activities/frontmatter"

RSpec.describe Activities::Frontmatter do
  let(:doc_with_fm) do
    <<~MD
      ---
      type: activity
      date: 2026-05-15
      ---

      body content
    MD
  end

  it "parses frontmatter and body" do
    result = described_class.parse(doc_with_fm)
    expect(result.frontmatter).to eq("type" => "activity", "date" => Date.new(2026, 5, 15))
    expect(result.body).to eq("body content\n")
  end

  it "returns nil frontmatter and full body for docs without frontmatter" do
    result = described_class.parse("just body\n")
    expect(result.frontmatter).to be_nil
    expect(result.body).to eq("just body\n")
  end

  it "serializes back to a fenced YAML block followed by a blank line and body" do
    result = described_class.parse(doc_with_fm)
    rendered = described_class.render(result.frontmatter, result.body)
    expect(rendered).to start_with("---\n")
    expect(rendered).to include("type: activity")
    expect(rendered).to include("date: 2026-05-15")
    expect(rendered).to end_with("body content\n")
  end
end
