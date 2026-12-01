# Changelog

## 1.1.0

In-context editing and a new admin page.

### Upgrading from 1.0

- **Edit mode is on in development.** The engine now installs `Autochthon::Middleware`, so in development every request the `authorize` hook grants renders in edit mode: `I18n.t` String output carries invisible zero-width markers and HTML pages load the editor. Code that compares strings against translations can behave differently in edit mode (see "Trade-offs" in the README). Set `Autochthon.edit_mode_in_development = false` to keep development pages unchanged until an editor turns edit mode on.
- **`erubi` is a runtime dependency** (the admin views render with it, HTML-escaped by default).
- **The React admin bundle is gone.** `public/bundle.js` and its JavaScript sources (`web/`) are removed; nothing in your app referenced them.

### Added

- **In-context editing.** Click translated text on any page of a Rails app to edit it in a dialog showing its key, locale, raw stored value and interpolation variables. **Save** stores the value and shows it, as text, in every occurrence of the key on the page (text, attributes, `<option>`s, the page title) without a reload; a value with interpolation variables or HTML is stored and its elements are marked stale ("Reload to see changes") instead. **Save & reload** stores it and reloads. `Autochthon::Middleware` (installed by the engine) annotates `I18n.t` String output with zero-width markers in edit mode and injects a key table and the `editor.js`/`dialog.js` scripts into HTML pages; the editor strips the markers and writes values with `textContent`.
- **Right-click menu for what is not clickable text**: `placeholder`, `title`, `alt` and `value` attributes (and any other attribute), the page `<title>`, translated `<meta>` content and `<option>` text.
- **Edit-mode toggle, in any environment.** The admin page header turns edit mode on or off for the editor's browser (`POST /edit_mode`, behind the `authorize` hook and the same-origin JSON checks) with a signed (HMAC-SHA256), `HttpOnly`, `SameSite=Lax` `autochthon_edit_mode` cookie. Edit mode needs that cookie (or, without one, development) plus a passing `authorize` check on every request; an unsigned or tampered cookie is ignored, and turning it off overrides the development default. New settings: `Autochthon.edit_mode_in_development` (default `true`) and `Autochthon.edit_mode_secret` (under Rails, derived from `secret_key_base` by default; without one the toggle is refused).
- **Skip list.** `Autochthon.unannotated_keys` (default `date.* time.* number.* i18n.* support.*`; extend or replace it) lists keys used as formats, which edit mode never annotates, so dates, times and numbers render as normal. Values not stored as a String under their key (procs, plurals, links, defaults) are not annotated either.
- **Markers kept where they belong.** In edit mode the middleware strips markers from `<script>` and `<style>` contents, from HTML fragments and from every non-HTML response (JSON, CSV, files, streams), streaming large bodies chunk by chunk. Under Rails, edit-mode requests neither read nor write the fragment cache, and mail renders and delivers with annotation suspended, so it carries no markers.
- `GET /translations/lookup?locale=&key=` returns the raw stored value of one key.
- `AutochthonDialog.open` (from `dialog.js`) takes an optional `onSave` callback; the plain **Save** button only appears when one is given.

### Changed

- **Admin page rewritten as server-rendered HTML.** The admin page is now an ERB view with a small stylesheet and script served from the mount point, with no inline scripts or styles (strict-CSP friendly) and no build step. It lists the String translations, searches keys and values (`?q=`) and filters by locale (`?locale=`) on the server, and edits a row in the same dialog as in-context editing. Keys, locales and values are HTML-escaped.

### Removed

- The frozen 2016 React bundle (`public/bundle.js`) and its unbuildable JavaScript source and toolchain (`web/`).

## 1.0.0

The "maintained again" release for Rails 8.1.

### Breaking changes

- **Ruby 3.3+ and Rails 8.1.** Older Ruby and Rails versions are no longer supported. Rails `main` is tested in CI, allowed to fail.
- **Sinatra 4 and Rack 3.** The gem now requires `sinatra ~> 4.0` (Rack 3, as Rails 8.1 uses); `sinatra-contrib` is no longer a dependency.
- **In-page editor removed.** The legacy right-click editor for missing translations (loaded with `//= require 'autochthon/application'`) depended on Sprockets and jQuery, so it cannot work on a default Rails 8 app. Remove that `require` line from your JavaScript manifest. In-context editing returns in 1.1.
- **`autochthon:create` removed.** Its unversioned migration failed on Rails 5+. Run `bin/rails generate autochthon:install` and `bin/rails db:migrate` instead.
- **Simple backend refuses production.** `Autochthon::Backend::Simple.new` raises `Autochthon::ConfigurationError` in production (`Rails.env`, else `RACK_ENV`). Use the ActiveRecord or Redis backend, or pass `allow_in_production: true`.
- **Access denied by default outside development and test.** Configure `Autochthon.authorize = ->(request) { ... }` (a truthy result grants access); without it every request gets 403 and a warning is logged at boot.
- **Same-origin JSON writes.** Write requests must be same-origin (`Sec-Fetch-Site: same-origin`, or a matching `Origin`) and `application/json`; others get 403 (cross-origin) or 415 (wrong content type).
- **String translations only.** `GET /translations` (and `Backend#all`) lists only String translations on every backend, skipping Arrays, Symbols, Numerics, booleans, nil and Procs such as `date.day_names` or `number.format.precision`. `POST /translations` answers 422 with a JSON `error` and stores nothing unless `locale` and `key` are non-empty Strings and `value` is a String; malformed JSON gets 400. The API does not guard against direct requests that overwrite non-String translations or namespaces; the admin UI only offers String translations.
- **No sessions.** The app no longer enables Sinatra sessions, and the `ActionDispatch::Request::Session#each` monkeypatch is gone.

### Added

- `bin/rails generate autochthon:install` writes a versioned migration for the `translations` table, an initializer that sets the ActiveRecord backend and mount point, and the route mounting `Autochthon::Web`.
- A release workflow publishing to RubyGems.org with trusted publishing when a `vX.Y.Z` tag is pushed.

### Changed

- The ActiveRecord backend requires `i18n-active_record` 1.4.x; the Redis backend is tested with `redis-i18n` 0.8 on `redis` 6.1. Both stay optional: add them to your app's Gemfile.
- `autochthon:import` copies every non-Proc value, including the non-String ones the UI hides, so apps whose only I18n backend is the database or Redis keep Rails' date and number data. It enumerates them with `Backend#leaves`.

### Fixed

- The Redis backend lists stored values as they are, instead of crashing on nil or false values.
- The ActiveRecord backend lists booleans as booleans rather than their marker characters, and skips Proc rows instead of listing their source code.
