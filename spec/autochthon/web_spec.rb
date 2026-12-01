# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autochthon::Web,
               with_backend: Autochthon::Backend::Simple do
  describe "/" do
    it "serves the html file" do
      get '/'
      expect(last_response).to be_ok
      expect(last_response.content_type).to eq('text/html;charset=utf-8')
    end

    it "does not serve the view template as a static file" do
      get '/index.erb'
      expect(last_response.status).to eq(404)
    end
  end

  describe "GET /translations" do
    let!(:translation) do
      Autochthon.backend.store_translations(:en, 'key' => 'value')
    end

    it 'serves all translations' do
      get_json "/translations"
      expect(JSON.parse(last_response.body)).
        to include('key' => 'key', 'value' => 'value', 'locale' => 'en')
    end
  end

  describe "GET /translations/lookup" do
    before do
      Autochthon.backend.store_translations(:en, {greeting: 'Hello, %{name}!', shop: {title: 'Shop'},
                                                  date: {day_names: %w[Sunday Monday]}})
      Autochthon.backend.store_translations(:pl, {greeting: 'Cześć, %{name}!'})
    end

    def lookup(params)
      fetch_json "/translations/lookup", params
      JSON.parse(last_response.body)
    end

    it 'serves the raw stored value, placeholders and all' do
      expect(lookup(locale: 'en', key: 'greeting'))
        .to eq('key' => 'greeting', 'locale' => 'en', 'value' => 'Hello, %{name}!')
      expect(last_response.content_type).to eq('application/json')
    end

    it 'serves the value of the requested locale and nested key' do
      expect(lookup(locale: 'pl', key: 'greeting')).to include('value' => 'Cześć, %{name}!')
      expect(lookup(locale: 'en', key: 'shop.title')).to include('value' => 'Shop')
    end

    [{key: 'missing'}, {locale: 'de'}, {key: 'date.day_names'}, {key: 'shop'}].each do |params|
      it "answers 404 for #{params.inspect}, which has no String value" do
        lookup({locale: 'en', key: 'greeting'}.merge(params))

        expect(last_response.status).to eq(404)
        expect(JSON.parse(last_response.body)).to include('error')
      end
    end

    [{key: ''}, {locale: ''}, {key: nil}, {locale: nil}].each do |params|
      it "rejects #{params.inspect} with 422" do
        fetch_json "/translations/lookup", {locale: 'en', key: 'greeting'}.merge(params).compact

        expect(last_response.status).to eq(422)
      end
    end

    {'cross-site' => {"HTTP_SEC_FETCH_SITE" => "cross-site"},
     'no proof of origin' => {},
     'another Origin' => {"HTTP_ORIGIN" => "http://evil.example"}}.each do |name, headers|
      it "refuses a request with #{name} with 403, like the write endpoints" do
        get "/translations/lookup", {locale: 'en', key: 'greeting'}, RSpecMixin::JSON_HEADERS.merge(headers)

        expect(last_response.status).to eq(403)
      end
    end

    it 'accepts a request whose Origin matches' do
      get "/translations/lookup", {locale: 'en', key: 'greeting'},
          RSpecMixin::JSON_HEADERS.merge("HTTP_ORIGIN" => "http://example.org")

      expect(last_response).to be_ok
    end

    it 'goes through the authorize hook' do
      Autochthon.authorize = ->(_request) { false }

      fetch_json "/translations/lookup", locale: 'en', key: 'greeting'

      expect(last_response.status).to eq(403)
    ensure
      Autochthon.authorize = nil
    end
  end

  describe "POST /translations" do
    it 'stores the 1 level translation' do
      post_json "/translations", {locale: 'en', key: 'foo', value: 'bar'}

      expect(Autochthon.backend.translate(:en, 'foo')).to eq('bar')
    end

    it 'stores the multiple level translation' do
      post_json "/translations", {locale: 'en', key: 'foo.baz', value: 'bar'}

      expect(Autochthon.backend.translate(:en, 'foo.baz')).to eq('bar')
    end

    [['a'], {'a' => 'b'}, 3, true, nil].each do |value|
      it "rejects a #{value.inspect} value with 422, storing nothing" do
        post_json "/translations", {locale: 'en', key: 'foo', value: value}

        expect(last_response.status).to eq(422)
        expect(JSON.parse(last_response.body)).to include('error' => a_string_including('value'))
        expect(Autochthon.backend.translate(:en, 'foo', default: nil)).to be_nil
      end
    end

    [{key: nil}, {key: 3}, {key: ''}, {locale: nil}, {locale: ['en']}, {locale: ''}].each do |field|
      it "rejects a payload with #{field.inspect} with 422" do
        post_json "/translations", {locale: 'en', key: 'foo', value: 'bar'}.merge(field)

        expect(last_response.status).to eq(422)
      end
    end

    it "rejects a payload that is not a JSON object with 422" do
      post "/translations", '["en", "foo", "bar"]', RSpecMixin::WRITE_HEADERS

      expect(last_response.status).to eq(422)
    end

    it "rejects malformed JSON with 400" do
      post "/translations", '{"locale":', RSpecMixin::WRITE_HEADERS

      expect(last_response.status).to eq(400)
    end
  end

  describe "authorization" do
    after { Autochthon.authorize = nil }

    context "with no authorize hook configured" do
      it "allows requests in development" do
        with_rack_env('development') { get_json "/translations" }
        expect(last_response).to be_ok
      end

      it "allows requests in test" do
        with_rack_env('test') { get_json "/translations" }
        expect(last_response).to be_ok
      end

      it "forbids reads, writes and the admin page in production" do
        with_rack_env('production') do
          get '/'
          expect(last_response.status).to eq(403)

          get_json "/translations"
          expect(last_response.status).to eq(403)

          post_json "/translations", {locale: 'en', key: 'foo', value: 'bar'}
          expect(last_response.status).to eq(403)
        end
        expect(Autochthon.backend.translate(:en, 'foo', default: nil)).to be_nil
      end

      it "logs a warning when the app is built in production" do
        with_rack_env('production') do
          expect { Autochthon::Web.new }.
            to output(/Autochthon\.authorize.*403/m).to_stderr
        end
      end

      it "does not warn when the app is built in development" do
        with_rack_env('development') do
          expect { Autochthon::Web.new }.not_to output.to_stderr
        end
      end
    end

    context "with an authorize hook" do
      it "passes the request to the hook" do
        seen = nil
        Autochthon.authorize = ->(request) { seen = request; true }

        get_json "/translations"

        expect(last_response).to be_ok
        expect(seen.path_info).to eq('/translations')
      end

      it "forbids reads and writes when the hook returns false" do
        Autochthon.authorize = ->(_request) { false }

        get '/'
        expect(last_response.status).to eq(403)

        get_json "/translations"
        expect(last_response.status).to eq(403)

        post_json "/translations", {locale: 'en', key: 'foo', value: 'bar'}
        expect(last_response.status).to eq(403)
        expect(Autochthon.backend.translate(:en, 'foo', default: nil)).to be_nil
      end

      it "allows requests in production when the hook returns true" do
        Autochthon.authorize = ->(_request) { true }

        with_rack_env('production') { get_json "/translations" }

        expect(last_response).to be_ok
      end

      it "does not warn when the app is built in production" do
        Autochthon.authorize = ->(_request) { true }

        with_rack_env('production') do
          expect { Autochthon::Web.new }.not_to output.to_stderr
        end
      end
    end
  end

  describe "write protection" do
    let(:payload) { {locale: 'en', key: 'foo', value: 'bar'}.to_json }
    let(:json) { {"CONTENT_TYPE" => "application/json"} }

    def stored
      Autochthon.backend.translate(:en, 'foo', default: nil)
    end

    it "accepts a JSON POST whose Origin matches the request" do
      post "/translations", payload, json.merge("HTTP_ORIGIN" => "http://example.org")

      expect(last_response).to be_ok
      expect(stored).to eq('bar')
    end

    it "accepts a JSON POST marked Sec-Fetch-Site: same-origin" do
      post "/translations", payload, json.merge("HTTP_SEC_FETCH_SITE" => "same-origin")

      expect(last_response).to be_ok
      expect(stored).to eq('bar')
    end

    it "compares the Origin with the proxied scheme and host" do
      post "/translations", payload,
           json.merge("HTTP_ORIGIN" => "https://translations.example.com",
                      "HTTP_X_FORWARDED_PROTO" => "https",
                      "HTTP_X_FORWARDED_HOST" => "translations.example.com")

      expect(last_response).to be_ok
    end

    it "rejects a POST from another origin" do
      post "/translations", payload, json.merge("HTTP_ORIGIN" => "http://evil.example")

      expect(last_response.status).to eq(403)
      expect(stored).to be_nil
    end

    it "rejects a POST from the same host on another port" do
      post "/translations", payload, json.merge("HTTP_ORIGIN" => "http://example.org:8080")

      expect(last_response.status).to eq(403)
    end

    it "rejects a cross-site POST even when its Origin looks local" do
      post "/translations", payload,
           json.merge("HTTP_ORIGIN" => "http://example.org", "HTTP_SEC_FETCH_SITE" => "cross-site")

      expect(last_response.status).to eq(403)
    end

    %w[same-site none].each do |site|
      it "rejects a POST marked Sec-Fetch-Site: #{site}" do
        post "/translations", payload, json.merge("HTTP_SEC_FETCH_SITE" => site)

        expect(last_response.status).to eq(403)
      end
    end

    it "rejects a POST with neither Origin nor Sec-Fetch-Site" do
      post "/translations", payload, json

      expect(last_response.status).to eq(403)
      expect(stored).to be_nil
    end

    it "rejects a POST with an opaque (null) Origin" do
      post "/translations", payload, json.merge("HTTP_ORIGIN" => "null")

      expect(last_response.status).to eq(403)
    end

    ["text/plain", "application/x-www-form-urlencoded", "multipart/form-data", nil].each do |type|
      it "rejects a same-origin POST with content type #{type.inspect} as 415" do
        post "/translations", payload,
             {"CONTENT_TYPE" => type, "HTTP_ORIGIN" => "http://example.org"}.compact

        expect(last_response.status).to eq(415)
        expect(stored).to be_nil
      end
    end

    it "accepts a JSON content type with a charset parameter" do
      post "/translations", payload,
           {"CONTENT_TYPE" => "application/json; charset=utf-8", "HTTP_ORIGIN" => "http://example.org"}

      expect(last_response).to be_ok
    end

    it "applies to every write method, matched or not" do
      %w[PUT PATCH DELETE].each do |verb|
        request "/translations", method: verb, input: payload,
                "CONTENT_TYPE" => "application/json", "HTTP_ORIGIN" => "http://evil.example"
        expect(last_response.status).to eq(403), "#{verb} got #{last_response.status}"
      end
    end

    it "does not require Origin on reads" do
      get "/translations"

      expect(last_response).to be_ok
    end
  end

  it "runs without session middleware" do
    expect(described_class.sessions?).to be(false)

    get '/'
    expect(last_response.headers['set-cookie']).to be_nil
  end
end
