# frozen_string_literal: true

require 'erb'
require 'erubi'
require 'json'
require 'sinatra/base'
require_relative 'configuration'
require_relative 'edit_mode'

module Autochthon
  class Web < Sinatra::Base
    set :root, File.expand_path(File.dirname(__FILE__) + "/../..")
    set :views, "#{root}/views"
    # Views render with Erubi, where <%= escapes HTML; <%== is the explicit
    # opt-out. Erubi is a dependency, so Tilt never falls back to plain ERB,
    # which would ignore the option and output unescaped.
    set :erb, engine_class: Erubi::Engine, escape: true

    # Under Rails the engine warns once at boot (after_initialize); plain Rack
    # has no boot hook, so warn when the app is built (first request).
    def self.new(*)
      Autochthon.warn_if_unprotected unless defined?(Autochthon::Engine)
      super
    end

    WRITE_METHODS = %w[POST PUT PATCH DELETE].freeze

    # Every request passes the authorize hook; write requests must also be
    # same-origin JSON, which a cross-site form or no-cors fetch cannot forge.
    before do
      halt 403 unless Autochthon.authorized?(request)
      if WRITE_METHODS.include?(request.request_method)
        halt 403 unless same_origin?
        halt 415 unless request.media_type == 'application/json'
      end
    end

    # Sec-Fetch-Site is set by the browser and cannot be forged by page
    # script, so when present it decides; older clients fall back to Origin.
    def same_origin?
      fetch_site = request.get_header('HTTP_SEC_FETCH_SITE')

      if fetch_site
        fetch_site == 'same-origin'
      else
        request.get_header('HTTP_ORIGIN') == request.base_url
      end
    end

    def json
      @json ||= JSON.parse(request.body.read, symbolize_names: true)
    rescue JSON::ParserError
      halt_with_error 400, "the request body is not valid JSON"
    end

    def halt_with_error(status, message)
      content_type :json
      halt status, {error: message}.to_json
    end

    # The payload must be an object with a non-empty String locale and key
    # and a String value; anything else is refused before reaching the backend.
    def translation_params
      halt_with_error 422, "the request body must be a JSON object" unless json.is_a?(Hash)

      locale, key, value = json.values_at(:locale, :key, :value)
      halt_with_error 422, "locale must be a non-empty String" unless present_string?(locale)
      halt_with_error 422, "key must be a non-empty String" unless present_string?(key)
      halt_with_error 422, "value must be a String" unless value.is_a?(String)

      [locale, key, value]
    end

    # The payload must be {"enabled": true|false}.
    def edit_mode_param
      halt_with_error 422, 'the request body must be a JSON object: {"enabled": true|false}' unless json.is_a?(Hash)

      enabled = json[:enabled]
      halt_with_error 422, "enabled must be true or false" unless [true, false].include?(enabled)

      enabled
    end

    def present_string?(object)
      object.is_a?(String) && !object.empty?
    end

    # A query parameter as a String; a missing or structured one (?q[]=x) is "".
    def string_param(name)
      value = params[name]
      value.is_a?(String) ? value : ''
    end

    # The backend's String translations with String keys and locales, sorted
    # by key then locale, as the admin page lists them.
    def listed_translations
      Autochthon.backend.all
        .map { |translation| translation.merge(key: translation[:key].to_s, locale: translation[:locale].to_s) }
        .sort_by { |translation| translation.values_at(:key, :locale) }
    end

    def matches?(translation, query)
      return true if query.empty?

      query = query.downcase
      translation[:key].downcase.include?(query) || translation[:value].downcase.include?(query)
    end

    def expand_translation(key, value)
      *keys, tail = key.split(I18n::Backend::Flatten::FLATTEN_SEPARATOR)

      keys.reverse.inject(tail => value) do |out, k|
        {k => out}
      end
    end

    # The admin page: the String translations, optionally narrowed to one
    # locale (?locale=) and by a search (?q=, matched case-insensitively
    # against key and value). Filtering is server-side, through the URL.
    get '/' do
      @query = string_param('q').strip
      @locale = string_param('locale')
      translations = listed_translations

      @total = translations.size
      # The listed locales, plus a requested one with nothing listed, so the
      # filter still shows what the table is narrowed to.
      @locales = (translations.map { |translation| translation[:locale] } + [@locale]).reject(&:empty?).uniq.sort
      @translations = translations.select do |translation|
        (@locale.empty? || translation[:locale] == @locale) && matches?(translation, @query)
      end
      @edit_mode = EditMode.enabled_for?(request)
      @edit_mode_toggleable = EditMode.toggleable?
      erb :index
    end

    get '/translations' do
      content_type :json

      Autochthon.backend.all.to_json
    end

    # The raw stored value of one key in one locale (placeholders such as
    # %{name} uninterpolated), for the in-context editing dialog. Only its
    # same-origin fetch may read it, like the write endpoints.
    get '/translations/lookup' do
      halt 403 unless same_origin?
      content_type :json

      locale, key = params.values_at('locale', 'key')
      halt_with_error 422, "locale must be a non-empty String" unless present_string?(locale)
      halt_with_error 422, "key must be a non-empty String" unless present_string?(key)

      value = Autochthon.backend.translate(locale, key, default: nil)
      halt_with_error 404, "no String translation of #{key} in #{locale}" unless value.is_a?(String)

      {key: key, locale: locale, value: value}.to_json
    end

    # Turns edit mode on or off for this browser ({"enabled": true|false}),
    # in any environment, by setting the signed edit-mode cookie (EditMode).
    post '/edit_mode' do
      content_type :json

      enabled = edit_mode_param
      cookie = EditMode.cookie(enabled, request)
      halt_with_error 503, "no secret signs the edit-mode cookie: set Autochthon.edit_mode_secret" unless cookie

      response.set_cookie(EditMode::COOKIE, cookie)
      {enabled: enabled}.to_json
    end

    post '/translations' do
      content_type :json

      locale, key, value = translation_params

      Autochthon.backend.store_translations(
        locale, 
        expand_translation(key, value),
        escape: false
      ).to_json
    end
  end
end
