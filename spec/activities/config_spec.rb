# frozen_string_literal: true

require "activities/config"

RSpec.describe Activities::Config do
  it "loads vault_path from YAML and expands ~" do
    with_tmpdir do |dir|
      path = dir.join("config.yml")
      path.write(<<~YAML)
        vault_path: "~/Documents/asonas/activities"
      YAML

      config = described_class.load(path)
      expect(config.vault_path).to eq(Pathname.new(Dir.home).join("Documents/asonas/activities"))
    end
  end

  it "raises when vault_path is missing" do
    with_tmpdir do |dir|
      path = dir.join("config.yml")
      path.write("{}\n")
      expect { described_class.load(path) }.to raise_error(KeyError)
    end
  end
end
