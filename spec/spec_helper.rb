# frozen_string_literal: true

$LOAD_PATH.unshift(File.expand_path("../lib", __dir__))

# Tests assume JST. Date.strftime("%Y-%m-%d") on getlocal Time depends on TZ.
ENV["TZ"] = "Asia/Tokyo"

require "fileutils"
require "tmpdir"
require "json"
require "yaml"
require "time"
require "date"
require "pathname"
require "webmock/rspec"
require "sqlite3"

Dir[File.expand_path("support/**/*.rb", __dir__)].each { |f| require f }

RSpec.configure do |config|
  config.expect_with :rspec do |c|
    c.syntax = :expect
  end
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed
end
