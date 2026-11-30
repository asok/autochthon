# Changelog

## Unreleased (1.0.0)

### Security (breaking)

- Access is denied by default outside development and test. Configure `Autochthon.authorize = ->(request) { ... }` (truthy grants access) for every other environment; without it every request gets 403 and a warning is logged at boot.
- Write requests must be same-origin (`Sec-Fetch-Site: same-origin` or a matching `Origin`) and `application/json`; others get 403 (cross-origin) or 415 (wrong content type).
- `Autochthon::Backend::Simple.new` raises `Autochthon::ConfigurationError` in production. Use the ActiveRecord or Redis backend, or pass `allow_in_production: true`.
- The app no longer enables Sinatra sessions, and the `ActionDispatch::Request::Session#each` monkeypatch is gone.

### Removed

- The legacy in-page editor (right-click to fill missing translations, loaded with `//= require 'autochthon/application'`). It depended on Sprockets and jQuery, so it cannot work on a default Rails 8 app. Remove that `require` line from your JavaScript manifest when upgrading. In-context editing returns in 1.1.
