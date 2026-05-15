# frozen_string_literal: true

RSpec.describe "sanity" do
  it "loads spec_helper" do
    expect(true).to be true
  end

  it "provides with_tmpdir helper" do
    with_tmpdir do |dir|
      expect(dir).to be_a(Pathname)
      expect(dir).to be_directory
    end
  end
end
