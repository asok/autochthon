# frozen_string_literal: true

require 'spec_helper'
require 'tempfile'

RSpec.describe Autochthon::Middleware, with_backend: Autochthon::Backend::Simple, i18n_backend: :autochthon do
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
    @mount_point, Autochthon.mount_point = Autochthon.mount_point, '/autochthon'
    I18n.backend.store_translations(:en, shop: {title: 'Shop'}, greeting: 'Hello, %{name}!')
  end

  after do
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

      it 'strips the markers from the body and drops the stale content length' do
        get '/'

        expect(last_response.body).to eq(page('<h1>Shop</h1><p>Hello, </script>!</p>'))
        expect(last_response.original_headers).not_to have_key('content-length')
      end
    end

    context 'when a page translates text inside <script> and <style>' do
      let(:host) do
        lambda do |_env|
          html = page(%(<script>var t = "#{I18n.t('shop.title')}";</script>) +
                      %(<STYLE media="all">p::after { content: "#{I18n.t('shop.title')}" }</STYLE>) +
                      "<h1>#{I18n.t('shop.title')}</h1>")
          [200, {'content-type' => 'text/html'}, [html]]
        end
      end

      it 'strips the markers there and keeps them in the text' do
        get '/'

        expect(last_response.body).to include('<script>var t = "Shop";</script>')
        expect(last_response.body).to include('<STYLE media="all">p::after { content: "Shop" }</STYLE>')
        expect(last_response.body).to include("<h1>#{Autochthon::Annotator.wrap(1, 'Shop')}</h1>")
      end
    end

    context 'when a translation that opens before a <script> closes inside it' do
      let(:host) do
        ->(_env) { [200, {'content-type' => 'text/html'}, [page("<p>#{I18n.t('intro_html')}</script></p>")]] }
      end

      it 'strips the closing marker from the script' do
        Autochthon.backend.store_translations(:en, intro_html: 'Shop<script>var a = 1;')

        get '/'

        expect(last_response.body).to include('<script>var a = 1;</script>')
      end
    end

    context 'when the response is an HTML fragment, with no </body> for the editor' do
      let(:host) { ->(_env) { [200, {'content-type' => 'text/html'}, ["<h1>#{I18n.t('shop.title')}</h1>"]] } }

      it 'strips every marker and injects nothing' do
        get '/'

        expect(last_response.body).to eq('<h1>Shop</h1>')
      end
    end

    context 'when a streamed body splits markers across chunks' do
      let(:host) do
        lambda do |_env|
          csv = "title,greeting\n#{I18n.t('shop.title')},#{I18n.t('greeting', name: 'Ada')}\n"
          # One byte per chunk: every marker is split.
          [200, {'content-type' => 'text/csv'}, csv.b.each_char.to_a]
        end
      end

      it 'strips them' do
        get '/'

        expect(last_response.body.force_encoding('UTF-8')).to eq("title,greeting\nShop,Hello, Ada!\n")
      end
    end

    context 'when the body translates lazily, as it streams' do
      let(:host) do
        body = Enumerator.new { |out| out << I18n.t('shop.title') << ';' }
        ->(_env) { [200, {'content-type' => 'text/plain'}, body] }
      end

      it 'strips what it yields' do
        Autochthon::Annotator.annotating(Autochthon::Annotator.new) { get '/' }

        expect(last_response.body).to eq('Shop;')
      end
    end

    context 'when the body is a streaming (callable) body' do
      let(:host) do
        lambda do |_env|
          title = I18n.t('shop.title').b
          body = lambda do |stream|
            stream.write(title.byteslice(0, 4))
            stream << title.byteslice(4..)
            stream.close
          end
          [200, {'content-type' => 'text/event-stream'}, body]
        end
      end

      it 'strips what it writes to the stream' do
        get '/'

        expect(last_response.body).to eq('Shop')
      end
    end

    context 'when the body is a file the request wrote translations to' do
      let(:file) { Tempfile.new(['export', '.csv']) }
      let(:host) do
        path = file.path
        lambda do |_env|
          I18n.t('shop.title')
          [200, {'content-type' => 'text/csv'}, Rack::Files::Iterator.new(path, [0...File.size(path)], {})]
        end
      end

      after { file.close! }

      it 'streams it with the markers stripped' do
        File.binwrite(file.path, "#{Autochthon::Annotator.wrap(1, 'Shop')},1\n" * 10_000)

        get '/'

        expect(last_response.body).to eq("Shop,1\n" * 10_000)
      end

      it 'leaves binary data that only looks like part of a marker unchanged' do
        data = (Autochthon::Annotator::CLOSE + "\xFF\x00" + Autochthon::Annotator::OPEN + "\x01").b * 3
        File.binwrite(file.path, data)

        get '/'

        expect(last_response.body.b).to eq(data)
      end
    end

    context 'when the body is a file and nothing was translated' do
      let(:host) { ->(_env) { Rack::Files.new(File.dirname(__FILE__)).call('PATH_INFO' => "/#{File.basename(__FILE__)}", 'REQUEST_METHOD' => 'GET') } }

      it 'leaves it to be served from disk, its length intact' do
        get '/'

        expect(last_response.original_headers['content-length']).to eq(File.size(__FILE__).to_s)
        expect(last_response.body).to eq(File.read(__FILE__))
      end
    end

    context 'when the response is partial content' do
      let(:host) do
        ->(_env) { [206, {'content-type' => 'text/plain', 'content-range' => 'bytes 0-12/40'}, [I18n.t('shop.title')]] }
      end

      it 'passes it through, as its byte range would no longer match' do
        get '/'

        expect(last_response.body).to eq(Autochthon::Annotator.wrap(1, 'Shop'))
      end
    end

    context 'when the body is encoded' do
      let(:host) do
        ->(_env) { [200, {'content-type' => 'text/plain', 'content-encoding' => 'identity'}, [I18n.t('shop.title')]] }
      end

      it 'passes it through, as it cannot see the markers' do
        get '/'

        expect(last_response.body).to eq(Autochthon::Annotator.wrap(1, 'Shop'))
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
