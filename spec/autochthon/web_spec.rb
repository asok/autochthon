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

  describe "the admin page" do
    def admin_page(params = {}, env = {})
      get '/', params, env
      expect(last_response).to be_ok
      Capybara.string(last_response.body)
    end

    def rows(page)
      page.all(:css, 'tbody tr').map do |row|
        row.all(:css, 'td').first(3).map(&:text)
      end
    end

    # Only the translations stored here, not the YAML files of loaded gems.
    around do |example|
      load_path, I18n.load_path = I18n.load_path, []
      example.run
    ensure
      I18n.load_path = load_path
    end

    before do
      Autochthon.backend.store_translations(:en, {shop: {title: 'Shop', cart: 'Your cart'}, greeting: 'Hello'})
      Autochthon.backend.store_translations(:pl, {shop: {title: 'Sklep'}, greeting: 'Cześć'})
    end

    it 'lists every String translation as key, locale and value, sorted by key then locale' do
      expect(rows(admin_page)).to eq([
        ['greeting',   'en', 'Hello'],
        ['greeting',   'pl', 'Cześć'],
        ['shop.cart',  'en', 'Your cart'],
        ['shop.title', 'en', 'Shop'],
        ['shop.title', 'pl', 'Sklep']
      ])
    end

    it 'escapes the keys, locales and values it shows' do
      Autochthon.backend.store_translations(:en, {'x<b>' => %q(<script>alert("v")</script> & 'q')})

      page = admin_page
      expect(last_response.body).not_to include('<script>alert', 'x<b>')
      expect(rows(page)).to include(['x<b>', 'en', %q(<script>alert("v")</script> & 'q')])
    end

    it 'searches keys and values, ignoring case, with ?q=' do
      expect(rows(admin_page(q: 'CART'))).to eq([['shop.cart', 'en', 'Your cart']])
      expect(rows(admin_page(q: 'sklep'))).to eq([['shop.title', 'pl', 'Sklep']])
      expect(rows(admin_page(q: 'shop.')).map(&:first)).to eq(%w[shop.cart shop.title shop.title])
    end

    it 'shows the search in the search field' do
      expect(admin_page(q: 'cart')).to have_field('q', with: 'cart')
    end

    it 'lists everything for a blank search' do
      expect(rows(admin_page(q: '  ')).size).to eq(5)
    end

    it 'ignores a search or locale that is not a plain value' do
      expect(rows(admin_page('q' => ['x'], 'locale' => {'a' => 'pl'})).size).to eq(5)
    end

    it 'filters by locale with ?locale=' do
      expect(rows(admin_page(locale: 'pl'))).to eq([['greeting', 'pl', 'Cześć'], ['shop.title', 'pl', 'Sklep']])
    end

    it 'combines the locale filter with the search' do
      expect(rows(admin_page(locale: 'en', q: 'shop'))).to eq([['shop.cart', 'en', 'Your cart'], ['shop.title', 'en', 'Shop']])
    end

    it 'offers every listed locale in the locale filter, the chosen one selected' do
      page = admin_page(locale: 'pl')

      expect(page.all(:css, 'select[name=locale] option').map { |o| [o.text, o.value] })
        .to eq([['All locales', ''], %w[en en], %w[pl pl]])
      expect(page).to have_select('locale', selected: 'pl')
    end

    it 'lists nothing, and says so, for a locale with no translations' do
      page = admin_page(locale: 'de')

      expect(rows(page)).to be_empty
      expect(page).to have_css('p', text: 'No translations match.')
    end

    it 'keeps showing a requested locale that has no translations as the active filter' do
      expect(admin_page(locale: 'de')).to have_select('locale', selected: 'de')
    end

    it 'loads its stylesheet and scripts, the shared dialog among them, from the mount point' do
      page = admin_page({}, 'SCRIPT_NAME' => '/autochthon')

      expect(page.all(:css, 'script', visible: :all).map { |s| s[:src] })
        .to eq(%w[/autochthon/dialog.js /autochthon/admin.js])
      expect(page.all(:css, 'link[rel=stylesheet]', visible: :all).map { |l| l[:href] })
        .to eq(%w[/autochthon/admin.css])
      expect(page).to have_css('body[data-mount-point="/autochthon"]')
      expect(page).to have_css('form[action="/autochthon/"]')
    end

    it 'has no inline script, style or event handler, so a strict CSP allows it' do
      body = admin_page.native.to_html

      expect(body).not_to match(/<script(?![^>]*\ssrc=)[^>]*>/)
      expect(body).not_to match(/<style\b|\sstyle=|\son[a-z]+=/i)
    end

    it 'gives each row an edit button naming its key and locale' do
      button = admin_page(q: 'Sklep').find(:css, 'tbody tr button')

      expect(button.text).to eq('Edit')
      expect(button['data-key']).to eq('shop.title')
      expect(button['data-locale']).to eq('pl')
    end

    %w[admin.js admin.css dialog.js].each do |asset|
      it "serves #{asset}" do
        get "/#{asset}"

        expect(last_response).to be_ok
      end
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

  describe "POST /edit_mode" do
    around do |example|
      mount_point, Autochthon.mount_point = Autochthon.mount_point, '/autochthon'
      Autochthon.edit_mode_secret = 'a' * 64
      Autochthon.authorize = ->(request) { !request.params.key?('visitor') }
      rack_env = ENV['RACK_ENV']
      example.run
    ensure
      ENV['RACK_ENV'] = rack_env
      Autochthon.mount_point = mount_point
      Autochthon.edit_mode_secret = nil
      Autochthon.authorize = nil
    end

    # Any environment: set after the backend is built (Simple refuses production).
    before { ENV['RACK_ENV'] = 'production' }

    def toggle(enabled)
      post_json "/edit_mode", {enabled: enabled}
    end

    def edit_mode_cookie
      last_response.headers['set-cookie'].to_s
    end

    # The admin page's account of edit mode for this browser.
    def edit_mode_shown
      get '/'
      Capybara.string(last_response.body).find(:css, '[data-autochthon="edit-mode"]').text
    end

    it "turns edit mode on for this browser, in any environment" do
      expect(edit_mode_shown).to include('Edit mode is off')

      toggle(true)

      expect(last_response).to be_ok
      expect(JSON.parse(last_response.body)).to eq('enabled' => true)
      expect(edit_mode_shown).to include('Edit mode is on')
    end

    it "turns edit mode off again" do
      toggle(true)
      toggle(false)

      expect(last_response).to be_ok
      expect(JSON.parse(last_response.body)).to eq('enabled' => false)
      expect(edit_mode_shown).to include('Edit mode is off')
    end

    it "turns off the development default" do
      with_rack_env('development') do
        expect(edit_mode_shown).to include('Edit mode is on')

        toggle(false)

        expect(edit_mode_shown).to include('Edit mode is off')
      end
    end

    it "sets a path-wide, HttpOnly, SameSite=Lax cookie" do
      toggle(true)

      expect(edit_mode_cookie).to start_with("#{Autochthon::EditMode::COOKIE}=on.")
      expect(edit_mode_cookie).to include('path=/;', 'httponly', 'samesite=lax')
      expect(edit_mode_cookie).not_to include('secure')
    end

    it "makes the cookie Secure over https" do
      post "https://example.org/edit_mode", {enabled: true}.to_json,
           RSpecMixin::JSON_HEADERS.merge("HTTP_ORIGIN" => "https://example.org")

      expect(last_response).to be_ok
      expect(edit_mode_cookie).to include('secure')
    end

    it "is forbidden to requests the authorize hook refuses" do
      post "/edit_mode?visitor", {enabled: true}.to_json, RSpecMixin::WRITE_HEADERS

      expect(last_response.status).to eq(403)
      expect(edit_mode_cookie).to be_empty
    end

    it "is forbidden from another origin" do
      post "/edit_mode", {enabled: true}.to_json, RSpecMixin::JSON_HEADERS.merge("HTTP_ORIGIN" => "http://evil.example")

      expect(last_response.status).to eq(403)
      expect(edit_mode_cookie).to be_empty
    end

    it "only takes JSON" do
      post "/edit_mode", "enabled=true", {"HTTP_ORIGIN" => "http://example.org",
                                          "CONTENT_TYPE" => "application/x-www-form-urlencoded"}

      expect(last_response.status).to eq(415)
      expect(edit_mode_cookie).to be_empty
    end

    [{}, {enabled: 'true'}, {enabled: nil}, [true]].each do |payload|
      it "refuses #{payload.to_json} with 422" do
        post "/edit_mode", payload.to_json, RSpecMixin::WRITE_HEADERS

        expect(last_response.status).to eq(422)
        expect(JSON.parse(last_response.body)).to include('error' => /enabled/)
        expect(edit_mode_cookie).to be_empty
      end
    end

    it "offers the toggle in the admin page header" do
      button = Capybara.string(get('/').body).find(:css, 'header button[data-autochthon-edit-mode]')

      expect(button.text).to eq('Turn on')
      expect(button['data-autochthon-edit-mode']).to eq('true')
    end

    [nil, ''].each do |secret|
      it "explains, instead of offering the toggle, with a #{secret.inspect} secret" do
        Autochthon.edit_mode_secret = secret
        page = Capybara.string(get('/').body)

        expect(page).to have_no_css('button[data-autochthon-edit-mode]')
        expect(page).to have_css('header', text: 'Set Autochthon.edit_mode_secret')
      end
    end

    it "is unavailable, setting no cookie, when no secret signs it" do
      Autochthon.edit_mode_secret = nil

      toggle(true)

      expect(last_response.status).to eq(503)
      expect(JSON.parse(last_response.body)).to include('error' => /edit_mode_secret/)
      expect(edit_mode_cookie).to be_empty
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
