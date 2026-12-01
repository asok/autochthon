# Changelog

## Unreleased

### Added

- **In-context editing (development).** Click translated text on any page of a Rails app to edit it in a dialog showing its key, locale and raw value; "Save & reload" stores it. `Autochthon::Middleware` (installed by the engine) annotates `I18n.t` output with zero-width markers in edit mode, which is on in development for requests the `authorize` hook grants, and injects a key table and the `editor.js`/`dialog.js` scripts into HTML pages.
- `GET /translations/lookup?locale=&key=` returns the raw stored value of one key.
- **Safe annotation scope.** Edit mode leaves keys used as formats unannotated (`Autochthon.unannotated_keys`, default `date.* time.* number.* i18n.* support.*`; extend or replace it), as well as text not stored as a String under its key (procs, plurals, links, defaults), so dates, times and numbers render as normal. Under Rails, edit-mode requests neither read nor write the fragment cache.
- **In-context editing of attributes and special contexts.** Right-click a translated element to edit the translations it shows outside its clickable text: `placeholder`, `title`, `alt` and `value` attributes (and any other attribute), the page `<title>`, and `<option>` text (from the `<select>`). The editor strips markers from every attribute and from the page title.
- **Markers kept where they belong.** In edit mode the middleware strips markers from `<script>` and `<style>` contents, from HTML fragments, and from every non-HTML response (JSON, CSV, files, streams), streaming large bodies chunk by chunk. Under Rails, mail renders and delivers with annotation suspended, so it carries no markers.
- **Plain "Save" updates the page in place.** Next to "Save & reload", the in-context dialog's **Save** stores the value and shows it, as text, in every occurrence of the key on the page (text, attributes, `<option>`s, the page title) without a reload. A value with interpolation variables or HTML is stored and its elements are marked stale (dashed outline, "Reload to see changes" notice) instead, so the page never shows an incorrect rendering. The dialog lists the value's interpolation variables. `AutochthonDialog.open` takes an optional `onSave` callback; the plain "Save" button only appears when one is given.
- **Edit-mode toggle, in any environment.** The admin page header shows whether edit mode is on in this browser and turns it on or off (`POST /edit_mode`, behind the `authorize` hook and the same-origin JSON checks). The toggle sets a signed (HMAC-SHA256), `HttpOnly`, `SameSite=Lax` `autochthon_edit_mode` cookie for the whole site; edit mode needs that cookie (or, without one, development) plus a passing `authorize` check on every request, and an unsigned or tampered cookie is ignored. Turning it off overrides the development default. `Autochthon.edit_mode_in_development = false` disables that default. The signing secret, `Autochthon.edit_mode_secret`, defaults under Rails to a key derived from `secret_key_base`; without one the toggle is refused.

### Changed

- **Admin page rewritten as server-rendered HTML.** The admin page is now an ERB view with a small stylesheet and script served from the mount point, with no inline scripts or styles (strict-CSP friendly). It lists the String translations, searches keys and values (`?q=`) and filters by locale (`?locale=`) on the server, and edits a row in the same dialog as in-context editing; **Save** shows the new value in the row. Keys, locales and values are HTML-escaped by default (views render with Erubi, now a runtime dependency).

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
