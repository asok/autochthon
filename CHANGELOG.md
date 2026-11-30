# Changelog

## Unreleased (1.0.0)

### Added

- `rails generate autochthon:install` writes a versioned migration for the `translations` table, an initializer that sets the ActiveRecord backend and mount point, and the route mounting `Autochthon::Web`.

### Changed

- The ActiveRecord backend requires `i18n-active_record` 1.4.x. It remains optional: add it to your app's Gemfile.

### Removed

- The `autochthon:create` rake task. Its unversioned migration failed on Rails 5+; run `bin/rails generate autochthon:install` and `bin/rails db:migrate` instead.
- The legacy in-page editor (right-click to fill missing translations, loaded with `//= require 'autochthon/application'`). It depended on Sprockets and jQuery, so it cannot work on a default Rails 8 app. Remove that `require` line from your JavaScript manifest when upgrading. In-context editing returns in 1.1.
