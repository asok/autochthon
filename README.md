# Autochthon

A simple Sinatra app for managing translations stored in YAML files, database or Redis.

Look at this as [localeapp](https://www.localeapp.com/) hosted in your application.

Video demonstration:

[![Video demonstration](http://img.youtube.com/vi/dOM3KTPEIEY/0.jpg)](https://youtu.be/dOM3KTPEIEY)

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'autochthon'
```

## Usage

### Rails application with ActiveRecord backend

#### Setup backend

Add this to your Gemfile and run `bundle install`:

```rb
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
* `config/initializers/autochthon.rb`, which sets `Autochthon.backend` to the ActiveRecord backend (with your YAML files as a fallback for keys not yet in the database) and `Autochthon.mount_point` (default `/autochthon`),
* a `mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"` line in `config/routes.rb`.

Then copy your existing YAML translations into the database with `bin/rails autochthon:import` (see [Import](#import)).

Probably you will want to use memoize so you don't generate a bunch of queries on each request; add to the initializer:

```rb
Autochthon::Backend::ActiveRecord.include(I18n::Backend::Memoize)
```

NOTE: this will not work when you have your web server running several ruby processes.
That is the process in which you'll update the translation will see the new value for it. But other requests might be served by another process which will have the old value.
If that's the case consider:
* not using memoization
* caching the translation with an expiration option
* using redis backend without memoization

### Rails application with Redis backend

#### Setup backend

Add this to your Gemfile:

```rb
gem 'redis-i18n'
```

Create file `config/initializers/autochthon.rb` with content:

```rb
require 'i18n/backend/redis'

I18n.backend = Autochthon.backend = Autochthon::Backend::Redis.new

Autochthon.mount_point = "your_mount_point"
```

### Rails application with Simple (YAML) backend

NOTE: this backend operates in memory only, per process. Meaning that your translations will not be persisted anywhere.
It is meant for development and demos: constructing it in production (`Rails.env.production?`, or `RACK_ENV=production` outside Rails) raises `Autochthon::ConfigurationError`.
For a demo host that runs with the production environment, opt in with `Autochthon::Backend::Simple.new(allow_in_production: true)`.

Create file `config/initializers/autochthon.rb` with content:

```rb
I18n.backend = Autochthon.backend = Autochthon::Backend::Simple.new

Autochthon.mount_point = "your_mount_point"
```

### Mount

Add this to the routes:

```rb
mount Autochthon::Web => Autochthon.mount_point, :as => 'autochthon'
```

### Authorization

Every request to the admin page and the JSON endpoints goes through the `authorize` hook (the static `public/bundle.js` is served without it; it holds no translation data).
It receives the request (a `Rack::Request`) and grants access when it returns a truthy value:

```rb
# config/initializers/autochthon.rb
Autochthon.authorize = ->(request) { request.env['warden']&.user&.admin? }
```

Without a hook, requests are allowed in development and test and get `403 Forbidden` in every other environment, and a warning is logged at boot.
The environment is `Rails.env` when Rails is loaded, else `RACK_ENV` (development when unset). Without an `authorize` hook outside development/test, a warning is logged at boot under Rails, or when the app is first built under plain Rack.

You can still wrap the mount in your router's authentication, e.g. with [devise](https://github.com/heartcombo/devise):

```rb
authenticate(:admin) do
  mount Autochthon::Web => '/autochthon', :as => 'autochthon'
end
```

### Cross-site request protection

Write requests (POST, PUT, PATCH, DELETE) must be same-origin and `application/json`.
Same-origin is proven by `Sec-Fetch-Site: same-origin`, or, when the browser does not send that header, by an `Origin` equal to the app's own scheme, host and port (forwarded headers are honoured, so set your proxy's `X-Forwarded-Proto`/`X-Forwarded-Host`).
Other writes get `403 Forbidden`; a same-origin write with another content type gets `415 Unsupported Media Type`.
The app no longer uses a session.

### Import

You can import existing translations from the I18n's simple backend (YAML files):

```
rake autochthon:import
```

If you want to only import specific locales you can do so:

```
LOCALES="en,fr" rake autochthon:import
```

## Examples

* rails application using ActiveRecord backend https://github.com/asok/autochthon_rails_example_app

## Development

In the dir `web/` run `npm install` fallowed by `npm run watch`.

That will compile the js files and put them in `public/bundle.js`.

Note: for a release you can run `npm run build`.

### Testing

`bundle exec rspec`

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/asok/autochthon.


## License

The gem is available as open source under the terms of the [MIT License](http://opensource.org/licenses/MIT).
