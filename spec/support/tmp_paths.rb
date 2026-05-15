# frozen_string_literal: true

module TmpPaths
  def with_tmpdir
    Dir.mktmpdir("activities-spec") do |dir|
      yield Pathname.new(dir)
    end
  end
end

RSpec.configure { |c| c.include TmpPaths }
