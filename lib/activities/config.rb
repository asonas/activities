# frozen_string_literal: true

require "pathname"
require "yaml"
require "activities"

module Activities
  Config = Data.define(:vault_path, :code_root, :data_dir) do
    def self.load(path)
      raw = YAML.safe_load_file(path, permitted_classes: [Symbol]) || {}
      vault_path = Pathname.new(File.expand_path(raw.fetch("vault_path")))
      code_root = Pathname.new(File.expand_path(raw["code_root"] || Activities::ROOT.to_s))
      data_dir = Pathname.new(File.expand_path(raw["data_dir"] || code_root.join("data").to_s))
      new(vault_path: vault_path, code_root: code_root, data_dir: data_dir)
    end
  end
end
