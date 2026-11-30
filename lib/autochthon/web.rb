# frozen_string_literal: true

require 'erb'
require 'json'
require 'sinatra/base'
require_relative 'configuration'

module Autochthon
  class Web < Sinatra::Base
    set :root, File.expand_path(File.dirname(__FILE__) + "/../..")
    set :views, "#{root}/views"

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
    end

    def expand_translation(key, value)
      keys = key.split(I18n::Backend::Flatten::FLATTEN_SEPARATOR)

      keys[0...-1].reverse.inject(keys.last => value) do |out, k|
        {k => out}
      end
    end

    get '/' do
      erb :index
    end

    get '/translations' do
      content_type :json

      Autochthon.backend.all.to_json
    end

    post '/translations' do
      content_type :json

      Autochthon.backend.store_translations(json[:locale],
                                            expand_translation(json[:key], json[:value]),
                                            escape: false).to_json
    end
  end
end
