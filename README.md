# Autochthon

A Sinatra app, mountable in Rails, for managing I18n translations stored in YAML files, a database (ActiveRecord) or Redis.

Look at this as [localeapp](https://www.localeapp.com/) hosted in your application. Editors change translations in two places:

* the **admin page**, a searchable table of every translation, mounted by default at `/autochthon`;
* **in-context editing**: in edit mode, click translated text right on the pages of your app to edit it.

Video demonstration (of 0.1, before the 1.1 admin page and in-context editing):

[![Video demonstration](http://img.youtube.com/vi/dOM3KTPEIEY/0.jpg)](https://youtu.be/dOM3KTPEIEY)

## Requirements

* Ruby 3.3 or newer (developed on Ruby 4.1).
* Rails 8.1. Rails `main` is tested in CI as an allowed-to-fail job, as an early warning.

Rails 8.1 is the only officially supported host. The core is a plain Rack (Sinatra 4) app, and the admin page and the JSON endpoints work under any Rack server, but parts of in-context editing rely on the Rails engine: it installs the middleware, defaults the edit-mode secret, bypasses the fragment cache and keeps markers out of mail. See [Outside Rails](#outside-rails).

Upgrading? See the [CHANGELOG](CHANGELOG.md): 1.0 has breaking changes from 0.1, and from 1.1 edit mode is on in development.

## Installation

Add Autochthon and the gems of the backend you pick (see [Backends](#backends)) to your Gemfile:

```ruby
gem 'autochthon'
```

## Backends

| Backend | Storage | Extra gems in your Gemfile | Use for |
| --- | --- | --- | --- |
| `Autochthon::Backend::ActiveRecord` | `translations` table | `gem 'i18n-active_record', '~> 1.4'` | production |
| `Autochthon::Backend::Redis` | Redis | `gem 'redis-i18n', '~> 0.8'` and `gem 'redis', '~> 6.1'` | production |
| `Autochthon::Backend::Simple` | memory of each process, loaded from your YAML files | none | development and demos only |

The backend gems are optional: Autochthon loads them only when they are in your bundle and does not depend on them, so add the ones you use to your app's Gemfile.

### ActiveRecord

Add the backend gem and run `bundle install`:

```ruby
gem 'autochthon'
gem 'i18n-active_record', '~> 1.4'
```

Run the install generator and migrate:

```
bin/rails generate autochthon:install
bin/rails db:migrate
```

The generator writes:

* a versioned migration creating the `translations` table,
* `config/initializers/autochthon.rb`, which sets `Autochthon.backend` to the ActiveRecord backend (chained with your YAML files as a fallback for keys not yet in the database), sets `Autochthon.mount_point` to `/autochthon`, and has a commented-out `Autochthon.authorize` example,
* a `mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"` line in `config/routes.rb`.

Then copy your existing YAML translations into the database:

```
bin/rails autochthon:import
```

To avoid a query per lookup you can memoize, in the initializer:

```ruby
Autochthon::Backend::ActiveRecord.include(I18n::Backend::Memoize)
```

The memo lives in each Ruby process, so with several processes (e.g. Puma workers) only the process that saved an edit sees it straight away; the others keep the old value. In that case skip memoization, cache with an expiry, or use the Redis backend without memoization.

### Redis

Add the backend gems and run `bundle install`:

```ruby
gem 'autochthon'
gem 'redis-i18n', '~> 0.8'
gem 'redis', '~> 6.1'
```

Create `config/initializers/autochthon.rb`:

```ruby
# With no argument it connects to localhost:6379, database 0.
I18n.backend = Autochthon.backend = Autochthon::Backend::Redis.new(ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))

Autochthon.mount_point = "/autochthon"
```

and mount the app (see [Mount](#mount)). `bin/rails autochthon:import` copies your YAML translations into Redis.

### Simple (development only)

The Simple backend keeps translations in the memory of each process, loaded from your YAML files. Edits are not written back to the files, are lost on restart and are not shared between processes.

It is meant for development and demos: constructing it in production (`Rails.env.production?`, or `RACK_ENV=production` outside Rails) raises `Autochthon::ConfigurationError`. For a demo host that runs in the production environment, opt in with `Autochthon::Backend::Simple.new(allow_in_production: true)`.

```ruby
# config/initializers/autochthon.rb
I18n.backend = Autochthon.backend = Autochthon::Backend::Simple.new

Autochthon.mount_point = "/autochthon"
```

## Mount

The install generator adds this to `config/routes.rb`; with the Redis or Simple backend add it yourself:

```ruby
mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"
```

The admin page is then at `/autochthon`.

## Security

### The `authorize` hook

Every request to the admin page and the JSON endpoints goes through `Autochthon.authorize`. It receives the request (a `Rack::Request`) and grants access when it returns a truthy value:

```ruby
# config/initializers/autochthon.rb
Autochthon.authorize = ->(request) { request.env["warden"]&.user&.admin? }
```

Without a hook, requests are allowed in development and test and get `403 Forbidden` in every other environment. The environment is `Rails.env` when Rails is loaded, else `RACK_ENV` (development when unset). Outside development and test, a missing hook logs a warning at boot under Rails, or when the app is first built under plain Rack.

The hook also decides [edit mode](#turning-edit-mode-on-and-off), so it runs on every page request of your app that would otherwise be in edit mode (in development, every request): keep it cheap, and make it work on any request, not only on the mount point's.

The static `public/admin.css`, `public/admin.js`, `public/editor.js` and `public/dialog.js` are served without the hook; they hold no translation data.

### Protect the mount with a route constraint

As defence in depth, also restrict the mount in your router, so requests from anyone else never reach Autochthon. Keep the `authorize` hook as well: outside development and test, Autochthon answers 403 without it even behind a constraint, and only the hook decides edit mode on your app's own pages, which no constraint around the mount covers.

With [Devise](https://github.com/heartcombo/devise):

```ruby
# config/routes.rb
authenticate :user, ->(user) { user.admin? } do
  mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"
end
```

Or with a custom constraint, any object responding to `matches?(request)`:

```ruby
# app/constraints/admin_constraint.rb
class AdminConstraint
  def matches?(request)
    User.find_by(id: request.session[:user_id])&.admin?
  end
end

# config/routes.rb
constraints AdminConstraint.new do
  mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"
end
```

With the custom constraint, a rejected request gets a 404 from the router. With Devise's `authenticate`, a signed-out visitor is redirected to sign in, and a signed-in user the block rejects gets a 404.

### Same-origin JSON writes

Write requests (POST, PUT, PATCH, DELETE) must be same-origin and `application/json`. Same-origin is proven by `Sec-Fetch-Site: same-origin`, or, when the browser does not send that header, by an `Origin` equal to the app's own scheme, host and port (forwarded headers are honoured, so set your proxy's `X-Forwarded-Proto`/`X-Forwarded-Host`). Other writes get `403 Forbidden`; a same-origin write with another content type gets `415 Unsupported Media Type`.

The app does not use a session.

## Admin page

The admin page lists every String translation as a table of key, locale and value, sorted by key.

* **Search** matches the key or the value, ignoring case. **Locale** narrows the table to one locale. Both are query parameters (`/autochthon?q=welcome&locale=pl`), so a filtered view can be bookmarked or shared.
* **Edit** on a row opens the same dialog as [in-context editing](#editing-a-translation). **Save** stores the value through `POST /translations` and shows it in the row; **Save & reload** reloads the page, keeping the search and filter.
* The header shows whether [edit mode](#turning-edit-mode-on-and-off) is on in your browser and turns it on or off.

It is plain server-rendered HTML (ERB, rendered with Erubi with HTML escaping on, so every key, locale and value is escaped) with a small stylesheet and script served from the mount point: no build step, no JavaScript toolchain, and no inline scripts or styles, so it works under a strict Content Security Policy.

## In-context editing

### How it works

In edit mode, `Autochthon::Middleware`, which the Rails engine installs in every environment, wraps each request of your app:

1. It decides whether the request is in [edit mode](#turning-edit-mode-on-and-off). If not, the request runs untouched.
2. While the request renders, every String result of `I18n.t` is wrapped in invisible zero-width Unicode markers carrying a short per-request id (except [what is not annotated](#what-is-not-annotated)).
3. Before `</body>` of an HTML response, it injects a JSON block (`<script type="application/json" id="autochthon-keys">`) mapping each id to its key and locale, and the `dialog.js` and `editor.js` scripts from the mount point. They are external and same-origin, so they work under a strict Content Security Policy without nonces. It removes markers from everything else (see [Where markers are removed](#where-markers-are-removed)).
4. In the browser, the editor strips the markers from the page's text, attributes and `<title>`, remembering which element shows which translation.

Values are always written to the page with `textContent`, never as HTML.

### Turning edit mode on and off

Edit mode is on for a request when `Autochthon.mount_point` is set, the [`authorize` hook](#the-authorize-hook) grants that request, and either:

* the browser's edit-mode cookie says on, or
* the browser has no valid edit-mode cookie and the app runs in development (unless `Autochthon.edit_mode_in_development = false`).

So in development every request the hook grants (every request, without a hook) is in edit mode, and in other environments nothing is until an editor turns it on.

Each editor turns edit mode on or off for their own browser with the toggle in the [admin page](#admin-page) header ("Edit mode is on in this browser", **Turn off** / **Turn on**). It works in any environment, production included. An explicit **Turn off** wins over the development default: the toggle sets a cookie saying off rather than deleting it.

The toggle (`POST /edit_mode` with `{"enabled": true|false}`, which goes through the `authorize` hook and the [same-origin JSON checks](#same-origin-json-writes) like every write) sets the `autochthon_edit_mode` cookie for the whole site (`path=/`), `HttpOnly`, `SameSite=Lax`, and `Secure` over https. It lasts until the browser session ends. Its value is signed with HMAC-SHA256, so an unsigned or tampered cookie is ignored. The cookie alone never grants anything: the hook runs on every page request of your app in edit mode, so a request it refuses never gets edit mode, even with the cookie. A route constraint around the mount therefore does not protect edit mode; the hook does. A query-parameter toggle was rejected, as it leaks through shared links.

The signing secret is `Autochthon.edit_mode_secret`. Under Rails it defaults to a key derived from the app's `secret_key_base` (`Rails.application.key_generator`), so there is nothing to configure; rotating `secret_key_base` turns every editor's toggle off. Without a secret, the toggle answers `503`, the admin page says so, and no cookie enables edit mode.

```ruby
# config/initializers/autochthon.rb
Autochthon.edit_mode_in_development = false # start with edit mode off in development too
```

### Editing a translation

**Click** translated text to open a dialog with its key, locale and raw stored value (placeholders such as `%{name}` included). The dialog edits the current locale, lists the value's interpolation variables (`%{name}`, `%<name>s`) so you keep them, and links to the admin page for other locales.

Translations that are not clickable text, such as a `placeholder`, `title`, `alt` or `value` attribute, the page `<title>` or an `<option>` in a `<select>`, are edited from a context menu: **right-click** an element showing translations to list every translation it shows (its text and attributes, those of the elements around it, the options of a `<select>`) plus the page's own (its `<title>`, any translated `<meta>` content), and pick one. Elsewhere, and when you hold **Shift**, right-click opens the browser's own menu. Clicking a form control (an input, select or textarea) works as normal; use the context menu for those.

* **Save** stores the value and updates the page in place, without a reload: every occurrence of the key on the page (its text, attributes, `<option>`s, the page `<title>`) shows the new value. When the value has interpolation variables or HTML (anything like a tag or an entity), the page cannot show it correctly on its own, so the value is stored, the page is left as it was, and the affected elements get a dashed outline plus a "Reload to see changes" notice. The same happens when the key's current rendering involves HTML (an `_html` value), as a plain value would leave its markup behind. Text a view transforms after `I18n.t` (`upcase`, `truncate`) shows the stored value as is until a reload.
* **Save & reload** stores the value and reloads the page.

### What is not annotated

Edit mode only annotates text it can save back to the key it came from, and leaves alone values that code uses rather than shows:

* **Keys used as formats (the skip list).** `I18n.l`, the number helpers and `Array#to_sentence` read `date.*`, `time.*`, `number.*`, `i18n.*` and `support.*` keys as formats, so `Autochthon.unannotated_keys` lists them by default and dates, times and numbers render in edit mode as they do normally. The patterns are shell-style globs (`*` matches dots too) matched against the full key. Extend or replace the list in an initializer:

  ```ruby
  # config/initializers/autochthon.rb
  Autochthon.unannotated_keys += %w[datetime.* activerecord.errors.*] # extend
  Autochthon.unannotated_keys = %w[date.* time.*]                      # or replace
  Autochthon.unannotated_keys = nil                                    # back to the default
  ```

* **Values that are not stored as a String**: Arrays, Hashes, results of a `default:`, of a Proc translation, of pluralization (`count:`) or of a Symbol link (the key it links to is annotated instead).

### Where markers are removed

Markers only reach places where the editor decodes them. In edit mode the middleware removes them:

* from the contents of `<script>` and `<style>` elements in HTML pages,
* from HTML responses without a `</body>` (fragments, which get no editor),
* from every non-HTML response: JSON, CSV, `send_data`, `send_file` and other file bodies, and streamed bodies (`ActionController::Live`, Rack streaming bodies). They are stripped chunk by chunk as they stream, so large files and long streams are never held in memory. Their `content-length` is dropped (the length changes), and file bodies lose `to_path`, so `Rack::Sendfile` does not hand them to the web server in edit mode. A file served while the request translated nothing (it cannot hold the request's markers) is left alone.

Responses with a `content-encoding` (e.g. compressed by the app) and partial content (`206`, whose byte range stripping would break) are passed through unchanged.

Under Rails, mailers render and deliver with annotation suspended: mail (subject, headers, parts, layouts, and whatever `before_deliver`/`after_deliver` callbacks, interceptors and observers translate) sent during an edit-mode request carries no markers, and the mailer's own fragment cache only ever holds unannotated fragments. Suspending annotation was chosen over stripping markers at delivery, which would have to rewrite every encoded header and MIME part (attachments included) and would miss mail rendered but not delivered, such as previews. Mail built with `Mail.new` directly, outside ActionMailer, is not covered.

The editor decodes the page once, when it loads. Markers stay in content it does not reach: `<template>` and `<noscript>` contents, content added later (Turbo frames and streams, script-rendered HTML), and what scripts that run before it read from the page.

### Fragment caching

Under Rails, edit-mode requests bypass the fragment cache: the `cache` view helper, `render collection:, cached: true` and `read_fragment`/`write_fragment` neither read nor write it (the controller's `perform_caching` reads false). Fragments cached by normal requests are not shown in edit mode, and annotated fragments are never cached for normal users. Since `perform_caching` is off, the controller's own `cache` blocks are skipped too, as is anything else that checks it. Direct `Rails.cache` calls in your own code are not bypassed. Pages in edit mode therefore render slower, as uncached.

### Trade-offs

* **Comparing strings.** In edit mode an annotated `I18n.t` result is not equal to the plain text: it carries invisible markers. Code that compares strings against `I18n.t(...)` (`params[:status] == t("status.active")`, `case` over translated labels, string keys built from translations) may behave differently in edit mode than normally, which includes development by default. Add such keys to `Autochthon.unannotated_keys`, or compare against keys rather than translated text.
* **Translations passed on rather than rendered** keep their markers: a translation handed to a mailer as an argument (rather than translated in the mailer), or stored in the database or a cache by your own code.
* **Encodings and escaping.** Markers are Unicode characters, so re-encoding a translation into a legacy encoding (e.g. `encode("Windows-1252")` for a CSV) raises in edit mode, and markers escaped by the app (`\u2063` in ASCII-only JSON) are not stripped.

### Outside Rails

Under another Rack framework, in-context editing works with less coverage, and is not officially supported:

* add the middleware yourself, in front of the app that renders your pages: `use Autochthon::Middleware`;
* set the signing secret for the toggle: `Autochthon.edit_mode_secret = ENV.fetch("AUTOCHTHON_SECRET")`;
* there is no fragment-cache bypass and no mail handling, so cached fragments and mail rendered in edit mode can carry markers.

## What can be edited

Only String translations are listed and editable. Arrays, Symbols, numbers, booleans, nil and Procs (such as `date.day_names` or `number.format.precision`) are not listed, on every backend.

`GET /translations/lookup?locale=en&key=shop.title` answers the raw stored value of one key as `{"key", "locale", "value"}` JSON, or 404 when the backend has no String value for it. Like the writes, it must be same-origin (else 403).

`POST /translations` requires a non-empty String `locale` and `key` and a String `value` (else 422; malformed JSON gets 400). It does not guard against a direct request that overwrites a non-String translation or a whole namespace with a String; the admin UI only offers String translations.

## Import

Copy translations from your YAML files into the configured backend:

```
bin/rails autochthon:import
```

Only specific locales:

```
LOCALES="en,fr" bin/rails autochthon:import
```

The import copies every value except Procs, including the non-String ones the admin UI hides, so apps whose only I18n backend is the database or Redis keep Rails' date and number data.

## Examples

* [autochthon_rails_example_app](https://github.com/asok/autochthon_rails_example_app): a Rails application using the ActiveRecord backend, with in-context editing.

## Development

```
bundle install
bundle exec rspec
```

The specs need a running Redis server (database 15, or set `TEST_REDIS_DB`) and Chrome for the browser feature specs (Cuprite). `RAILS_VERSION=main` runs them against Rails `main`.

The admin page (`views/index.erb`, `public/admin.css`, `public/admin.js`) and the in-context editor (`public/editor.js`, `public/dialog.js`) are plain files with no build step.

## Releasing

Maintainers release from `master` with RubyGems trusted publishing; no API key is stored.

1. Bump `Autochthon::VERSION` in `lib/autochthon/version.rb`, turn the CHANGELOG's Unreleased section into a heading for the version, optionally dated (`## 1.1.0 (YYYY-MM-DD)`), and merge to `master`.
2. Tag that commit with `v` plus the version and push the tag:

   ```
   git checkout master && git pull
   git tag -a v1.1.0 -m 'Autochthon 1.1.0'
   git push origin v1.1.0
   ```

The [Release workflow](.github/workflows/release.yml) runs the specs on the tagged commit, checks the commit is on `master` and the tag equals `v` + `Autochthon::VERSION`, and publishes with `rubygems/release-gem` from the `release` environment.

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/asok/autochthon.

## License

The gem is available as open source under the terms of the [MIT License](http://opensource.org/licenses/MIT).
