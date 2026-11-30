# Autochthon

Sinatra app (mountable in Rails) for editing I18n translations stored in YAML, ActiveRecord or Redis. Being modernized to Rails 8.1 (release 1.0) and then given in-context editing (release 1.1).

## Work comes from GitHub issues

Each ticket is a GitHub issue labelled `ready-for-agent` on `asok/autochthon` (one lives on `asok/autochthon_rails_example_app`). The issue body is the spec: its "What to build" and acceptance criteria are the completion criterion, and its native "blocked by" links gate when it can start. Read the full issue, including comments, before writing code.

## Branches

- 1.0 work integrates on `rails-8-upgrade`; 1.1 work integrates on `in-context-editing` (branched from `master` after 1.0 ships).
- One branch per ticket, named `issue-<number>-<slug>`, cut from the integration branch, with a PR back into it. The release tickets merge the integration branch into `master`.

## Toolchain

- Ruby is managed with chruby; develop on Ruby 4.1.0 (`chruby 4.1.0`; install with `ruby-install ruby 4.1.0` if missing). Supported floor is Ruby 3.3.
- Target framework is Rails 8.1 only, plus Rails `main` as an allowed-to-fail CI job.
- Browser feature specs run on Cuprite (headless Chrome).
- Redis backend specs need a running Redis server.

## Design decisions to keep

- Sinatra stays the core; the Rails engine is a thin wrapper. Keep core code Rack-generic even where only Rails is officially supported.
- Backend gems (`i18n-active_record`, `redis-i18n`) stay optional: the gem requires them lazily and does not declare them as runtime dependencies.
- The Simple backend is in-memory and per-process — a development/demo backend, guarded against production use.
- `public/bundle.js` is a frozen 2016 React build whose toolchain cannot be rebuilt; treat it as an opaque artifact until the 1.1 admin UI rewrite deletes it.
- Write endpoints are protected by the `authorize` hook plus same-origin JSON checks; every new endpoint goes through both.
- In-context editing (1.1) annotates `I18n.t` String output with zero-width Unicode markers and writes edited values to the DOM with `textContent`.
