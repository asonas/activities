# frozen_string_literal: true

require "yaml"
require "date"

module Activities
  module Frontmatter
    Parsed = Data.define(:frontmatter, :body)

    FENCE = "---"

    def self.parse(text)
      lines = text.lines
      if lines.first&.chomp == FENCE
        end_index = lines[1..].index { |l| l.chomp == FENCE }
        if end_index
          yaml_text = lines[1..end_index].join
          fm = YAML.safe_load(yaml_text, permitted_classes: [Date, Time]) || {}
          body_start = end_index + 2
          body_start += 1 if lines[body_start]&.chomp == ""
          body = lines[body_start..].join
          return Parsed.new(frontmatter: fm, body: body)
        end
      end
      Parsed.new(frontmatter: nil, body: text)
    end

    def self.render(frontmatter, body)
      return body if frontmatter.nil? || frontmatter.empty?

      yaml = YAML.dump(frontmatter).sub(/\A---\n/, "")
      "#{FENCE}\n#{yaml}#{FENCE}\n\n#{body}"
    end
  end
end
