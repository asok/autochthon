# frozen_string_literal: true

source "https://rubygems.org"

gemspec

# The Rails line to develop and test against, set by the CI matrix:
# RAILS_VERSION=8.1 (default) pins that release line, RAILS_VERSION=main
# tracks the rails/rails main branch. Use `gem "<rails gem>", *rails` for
# every Rails component so they all follow the same selection.
rails_version = ENV.fetch("RAILS_VERSION", "8.1")
rails = if rails_version == "main"
  [{ github: "rails/rails", branch: "main" }]
else
  ["~> #{rails_version}.0"]
end

# Optional backends. Autochthon requires these lazily; they are not runtime
# dependencies of the gem, so they live here for development and the specs.
group :backends do
  gem "activerecord", *rails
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
