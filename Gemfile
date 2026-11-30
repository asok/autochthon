# frozen_string_literal: true

source "https://rubygems.org"

gemspec

# Optional backends. Autochthon requires these lazily; they are not runtime
# dependencies of the gem, so they live here for development and the specs.
group :backends do
  gem "activerecord"
  gem "i18n-active_record", "~> 1.4", require: false
  # redis-i18n 0.8 -> redis-store ~> 1 (1.12 allows redis >= 4, < 7). Pin the
  # current redis line (6.x, built on redis-client) so the specs exercise it.
  gem "redis-i18n", "~> 0.8", require: false
  gem "redis", "~> 6.1", require: false
end

group :development, :test do
  gem "rake"
  gem "rackup"
  gem "puma"
  gem "debug"
end

group :test do
  gem "rspec"
  gem "rack-test"
  gem "capybara"
  gem "cuprite"
  gem "sqlite3"
  # Boots a throwaway Rails app to exercise the install generator end to end.
  gem "railties"
end
