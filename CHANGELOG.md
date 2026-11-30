# Changelog

## Unreleased (1.0.0)

### Added

- `rails generate autochthon:install` writes a versioned migration for the `translations` table, an initializer that sets the ActiveRecord backend and mount point, and the route mounting `Autochthon::Web`.

### Changed

- The ActiveRecord backend requires `i18n-active_record` 1.4.x. It remains optional: add it to your app's Gemfile.
- Only String translations are listed and editable. `GET /translations` (and `Backend#all`) skips Arrays, Symbols, Numerics, booleans, nil and Procs such as `date.day_names` or `number.format.precision`, on every backend. `POST /translations` answers 422 with a JSON `error` and stores nothing when `locale`, `key` or `value` is not a String (`locale` and `key` must also be non-empty). Malformed JSON gets 400. New keys and String keys save as before.
- The API does not guard against direct requests that overwrite non-String translations or namespaces; the admin UI only offers String translations.
- `autochthon:import` still copies every non-Proc value, including the non-String ones the UI hides, so apps whose only I18n backend is the database or Redis keep Rails' date and number data. It now enumerates them with `Backend#leaves`.
- The Redis backend lists stored values as they are, instead of crashing on nil or false values. The ActiveRecord backend lists booleans as booleans rather than their marker characters, and skips Proc rows instead of listing their source code.

### Security (breaking)

- Access is denied by default outside development and test. Configure `Autochthon.authorize = ->(request) { ... }` (truthy grants access) for every other environment; without it every request gets 403 and a warning is logged at boot.
- Write requests must be same-origin (`Sec-Fetch-Site: same-origin` or a matching `Origin`) and `application/json`; others get 403 (cross-origin) or 415 (wrong content type).
- `Autochthon::Backend::Simple.new` raises `Autochthon::ConfigurationError` in production. Use the ActiveRecord or Redis backend, or pass `allow_in_production: true`.
- The app no longer enables Sinatra sessions, and the `ActionDispatch::Request::Session#each` monkeypatch is gone.

### Removed

- The `autochthon:create` rake task. Its unversioned migration failed on Rails 5+; run `bin/rails generate autochthon:install` and `bin/rails db:migrate` instead.
- The legacy in-page editor (right-click to fill missing translations, loaded with `//= require 'autochthon/application'`). It depended on Sprockets and jQuery, so it cannot work on a default Rails 8 app. Remove that `require` line from your JavaScript manifest when upgrading. In-context editing returns in 1.1.
