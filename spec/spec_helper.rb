# frozen_string_literal: true

ENV["RACK_ENV"] = "test"

require "bundler/setup"
require "rack/test"
require "rspec"
require "capybara/rspec"
require "capybara/cuprite"

require "active_record"
require "i18n"
require "autochthon"

Capybara.app               = Autochthon::Web
Capybara.server            = :puma, { Silent: true }
Capybara.javascript_driver = :cuprite
Capybara.default_selector  = :xpath

Capybara.register_driver(:cuprite) do |app|
  # Cold Chrome starts on shared CI runners can exceed Ferrum's 10s default.
  Capybara::Cuprite::Driver.new(app, window_size: [1200, 800], headless: true,
                                     process_timeout: 30, timeout: 15)
end

module RSpecMixin
  include Rack::Test::Methods

  def app
    Autochthon::Web
  end

  JSON_HEADERS = {"CONTENT_TYPE" => "application/json"}.freeze
  # Writes must be same-origin; rack-test's default host is example.org.
  WRITE_HEADERS = JSON_HEADERS.merge("HTTP_ORIGIN" => "http://example.org").freeze

  def get_json(path, data = {})
    get path, data, JSON_HEADERS
  end

  # A same-origin fetch, as the in-context editing dialog makes.
  def fetch_json(path, data = {})
    get path, data, JSON_HEADERS.merge("HTTP_SEC_FETCH_SITE" => "same-origin")
  end

  def post_json(path, data)
    post path, data.to_json, WRITE_HEADERS
  end

  def put_json(path, data)
    put path, data.to_json, WRITE_HEADERS
  end

  def delete_json(path)
    delete path, {}, WRITE_HEADERS
  end

  def new_redis_backend
    Autochthon::Backend::Redis.new(db: ENV.fetch('TEST_REDIS_DB', 15))
  end
end

RSpec.configure do |c|
  c.include RSpecMixin

  c.before(:suite) do
    Autochthon.backend = I18n.backend
  end

  c.before(:each) do
    Autochthon.backend.instance_variable_set(:@translations, nil)
  end

  c.before(:each, with_backend: Autochthon::Backend::ActiveRecord) do
    Autochthon.backend = Autochthon::Backend::ActiveRecord.new

    unless I18n::Backend::ActiveRecord::Translation.table_exists?
      ActiveRecord::Schema.verbose = false
      # Mirrors the table created by `rails g autochthon:install`.
      ActiveRecord::Schema.define do
        create_table :translations do |t|
          t.string :scope
          t.string :locale
          t.string :key
          t.text :value
          t.text :interpolations
          t.boolean :is_proc, default: false

          t.timestamps
        end
      end
    end
  end

  c.before(:all, with_backend: Autochthon::Backend::ActiveRecord) do
    # Shared cache so the Capybara server thread sees the same in-memory database.
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: "file:autochthon_test?mode=memory&cache=shared")
  end

  c.after(:each, with_backend: Autochthon::Backend::ActiveRecord) do
    I18n::Backend::ActiveRecord::Translation.delete_all
  end

  c.before(:each, with_backend: Autochthon::Backend::Redis) do
    Autochthon.backend = new_redis_backend
  end

  c.after(:each, with_backend: Autochthon::Backend::Redis) do
    Autochthon.backend.store.flushdb
  end

  c.before(:each, with_backend: Autochthon::Backend::Simple) do
    Autochthon.backend = Autochthon::Backend::Simple.new
  end

  # Makes Autochthon.backend I18n's backend too, as the host app does, so
  # I18n.t reads the translations a spec stores (and annotates them).
  c.before(:each, i18n_backend: :autochthon) do
    @i18n_backend, I18n.backend = I18n.backend, Autochthon.backend
  end

  c.after(:each, i18n_backend: :autochthon) do
    I18n.backend = @i18n_backend
  end
end

RSpec.shared_examples_for :fetching_all_translations do
  describe "#all" do
    subject { Autochthon.backend }

    before do
      subject.store_translations(:en, {foo: {a:  'bar'}})
      subject.store_translations(:en, {baz: {b: 'bar'}})
      subject.store_translations(:pl, {foo: 'bar'})
    end

    it 'returns all translations' do
      expect(subject.all).to include(key: :"foo.a", value: "bar", locale: :en)
      expect(subject.all).to include(key: :"baz.b", value: "bar", locale: :en)
      expect(subject.all).to include(key: :foo,     value: "bar", locale: :pl)
    end

    it 'returns leaf translations only, not the nested hashes above them' do
      expect(subject.all).not_to include(a_hash_including(key: :foo, locale: :en))
      expect(subject.all).not_to include(a_hash_including(value: a_kind_of(Hash)))
    end

    it 'lists String translations only, skipping every other kind of value' do
      subject.store_translations(:de, {date: {day_names: %w[Sonntag Montag], order: [:day, :month]},
                                       number: {precision: 3, rate: 1.5,
                                                significant: false, strip: true,
                                                link: :'date.day_names', unset: nil,
                                                unit: 'Byte'}},
                                 escape: false)

      expect(subject.all([:de])).to eq([key: :"number.unit", value: 'Byte', locale: :de])
    end

    context 'passing in locales' do
      it 'returns translations for the passed locales only' do
        expect(subject.all([:pl])).to eq([key: :foo, value: "bar", locale: :pl])
      end
    end
  end
end

module EnvironmentHelpers
  def with_rack_env(name)
    original = ENV["RACK_ENV"]
    ENV["RACK_ENV"] = name
    yield
  ensure
    ENV["RACK_ENV"] = original
  end
end

RSpec.configure do |c|
  c.include EnvironmentHelpers
end
