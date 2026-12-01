# frozen_string_literal: true

require "socket"

module Activities
  # The machine name that labels sources only this machine can see.
  # yarukoto and save-conversation read the same VAULT_HOST.
  module Host
    module_function

    def name
      raw = ENV["VAULT_HOST"].to_s
      raw = Socket.gethostname.split(".").first.to_s if raw.empty?
      normalized = raw.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")
      raise "cannot tell this machine's name; set VAULT_HOST" if normalized.empty?

      normalized
    end
  end
end
