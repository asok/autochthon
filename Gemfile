# frozen_string_literal: true

source "https://rubygems.org"

gemspec

# Optional backends. Autochthon requires these lazily; they are not runtime
# dependencies of the gem, so they live here for development and the specs.
group :backends do
  gem "activerecord"
  gem "i18n-active_record", require: false
  gem "redis-i18n", require: false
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
end
