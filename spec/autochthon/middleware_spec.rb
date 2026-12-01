# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autochthon::Middleware, with_backend: Autochthon::Backend::Simple do
  def page(body)
    "<!doctype html><html><head><title>Shop</title></head><body>#{body}</body></html>"
  end

  let(:content_type) { 'text/html; charset=utf-8' }
  let(:host) do
    type = content_type
    lambda do |_env|
      html = page("<h1>#{I18n.t('shop.title')}</h1><p>#{I18n.t('greeting', name: '</script>')}</p>")
      [200, {'content-type' => type, 'content-length' => html.bytesize.to_s}, [html]]
    end
  end

  # Lint checks the middleware's response keeps to the Rack spec.
  def app
    Rack::Lint.new(described_class.new(host))
  end

  before do
    @i18n_backend, I18n.backend = I18n.backend, Autochthon.backend
    @mount_point, Autochthon.mount_point = Autochthon.mount_point, '/autochthon'
    I18n.backend.store_translations(:en, shop: {title: 'Shop'}, greeting: 'Hello, %{name}!')
  end

  after do
    I18n.backend = @i18n_backend
    Autochthon.mount_point = @mount_point
    Autochthon.authorize = nil
  end

  def key_table
    json = last_response.body[%r{<script type="application/json" id="autochthon-keys">(.*?)</script>}m, 1]
    JSON.parse(json)
  end

  context 'in edit mode' do
    around { |example| with_rack_env('development') { example.run } }

    it 'annotates the translations rendered by the app' do
      get '/'

      expect(last_response.body).to include("<h1>#{Autochthon::Annotator.wrap(1, 'Shop')}</h1>")
    end

    it 'injects the key table before </body>' do
      get '/'

      expect(key_table).to eq('1' => {'key' => 'shop.title', 'locale' => 'en'},
                              '2' => {'key' => 'greeting', 'locale' => 'en'})
      expect(last_response.body).to match(%r{<script type="application/json" id="autochthon-keys">.*</body></html>\z}m)
    end

    it 'injects the dialog and editor scripts from the mount point, same-origin' do
      get '/'

      expect(last_response.body).to include('<script src="/autochthon/dialog.js" defer></script>')
      expect(last_response.body)
        .to include('<script src="/autochthon/editor.js" data-mount-point="/autochthon" defer></script>')
    end

    it 'prefixes the mount point with the script name of an app mounted below the root' do
      get '/', {}, 'SCRIPT_NAME' => '/shop'

      expect(last_response.body).to include('src="/shop/autochthon/editor.js" data-mount-point="/shop/autochthon"')
    end

    context 'when a key could close the script element' do
      let(:host) { ->(_env) { [200, {'content-type' => 'text/html'}, [page(I18n.t('</script><b>'))]] } }

      it 'escapes it inside the key table' do
        Autochthon.backend.store_translations(:en, '</script><b>' => 'X')

        get '/'

        expect(last_response.body).not_to include('</script><b>')
        expect(key_table.dig('1', 'key')).to eq('</script><b>')
      end
    end

    it 'updates the content length' do
      get '/'

      expect(last_response.headers['content-length']).to eq(last_response.body.bytesize.to_s)
    end

    context 'when the response is not HTML' do
      let(:content_type) { 'application/json' }

      it 'injects nothing' do
        get '/'

        expect(last_response.body).not_to include('autochthon-keys')
      end
    end

    context 'when the app translates nothing' do
      let(:host) { ->(_env) { [200, {'content-type' => 'text/html'}, [page('<h1>Static</h1>')]] } }

      it 'leaves the page unchanged' do
        get '/'

        expect(last_response.body).to eq(page('<h1>Static</h1>'))
        expect(last_response.original_headers).to eq('content-type' => 'text/html')
      end
    end

    it 'gives neither markers nor the script to unauthorized requests' do
      Autochthon.authorize = ->(_request) { false }

      get '/'

      expect(last_response.body).to eq(page('<h1>Shop</h1><p>Hello, </script>!</p>'))
    end
  end

  it 'leaves the HTML unchanged outside edit mode' do
    with_rack_env('production') { get '/' }

    expect(last_response.body).to eq(page('<h1>Shop</h1><p>Hello, </script>!</p>'))
    expect(last_response.headers['content-length']).to eq(last_response.body.bytesize.to_s)
  end
end
