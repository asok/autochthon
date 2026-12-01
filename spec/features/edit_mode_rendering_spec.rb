# frozen_string_literal: true

require 'spec_helper'
require 'net/http'
require 'mail'
require_relative '../support/rails_app_fixture'

# What edit mode must not change on a Rails page (its own `bin/rails server`
# process, in development): formatted dates, times and numbers, what the
# fragment cache holds for normal requests, and every place markers would do
# harm: scripts and styles, non-HTML responses and mail.
RSpec.describe 'Rendering a Rails page in edit mode' do
  def self.app_files
    {
      'config/environments/development.rb' => <<~RUBY,
        Rails.application.configure do
          config.action_controller.perform_caching = true
          config.cache_store = :file_store, Rails.root.join("tmp/fragments")
          config.action_mailer.perform_caching = true
          config.action_mailer.delivery_method = :file
          config.action_mailer.file_settings = {location: Rails.root.join("tmp/mails")}
        end
      RUBY
      'config/initializers/autochthon.rb' => <<~RUBY,
        I18n.backend = Autochthon.backend = Autochthon::Backend::Simple.new
        Autochthon.mount_point = "/autochthon"
        # ?visitor marks a request as not an editor's: rendered normally.
        Autochthon.authorize = ->(request) { !request.params.key?("visitor") }
      RUBY
      'config/routes.rb' => <<~RUBY,
        Rails.application.routes.draw do
          mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"
          get "formats" => "pages#formats"
          get "cached" => "pages#cached"
          get "scripts" => "pages#scripts"
          get "export.json" => "exports#json"
          get "export.csv" => "exports#csv"
          get "download" => "exports#download"
          get "live" => "live#show"
          get "notify" => "pages#notify"
        end
      RUBY
      'config/locales/en.yml' => <<~YAML,
        en:
          shop:
            title: "Shop"
          notifier:
            welcome:
              subject: "Welcome to the shop"
              body: "Thanks for joining, %{name}."
      YAML
      'app/controllers/application_controller.rb' => <<~RUBY,
        class ApplicationController < ActionController::Base
        end
      RUBY
      'app/controllers/pages_controller.rb' => <<~RUBY,
        class PagesController < ApplicationController
          def formats; end
          def cached; end
          def scripts; end

          def notify
            Notifier.welcome(params.key?("visitor") ? "visitor@example.com" : "editor@example.com").deliver_now
            render :cached
          end
        end
      RUBY
      'app/controllers/exports_controller.rb' => <<~RUBY,
        class ExportsController < ApplicationController
          def json
            render json: {title: t("shop.title")}
          end

          def csv
            send_data "title\\n\#{t("shop.title")}\\n", type: "text/csv", filename: "export.csv"
          end

          def download
            path = Rails.root.join("tmp/download.txt")
            File.write(path, t("shop.title") * 10_000)
            send_file path, type: "text/plain"
          end
        end
      RUBY
      'app/controllers/live_controller.rb' => <<~RUBY,
        class LiveController < ApplicationController
          include ActionController::Live

          def show
            response.headers["Content-Type"] = "text/plain"
            3.times { response.stream.write("\#{t("shop.title")}\\n") }
          ensure
            response.stream.close
          end
        end
      RUBY
      'app/mailers/notifier.rb' => <<~RUBY,
        class Notifier < ActionMailer::Base
          default from: "shop@example.com"
          layout "mailer"
          before_deliver { headers["X-Shop"] = t("shop.title") }

          def welcome(to)
            mail(to: to)
          end
        end
      RUBY
      'app/views/layouts/mailer.html.erb' => <<~ERB,
        <html><body><h1><%= t("shop.title") %></h1><%= yield %></body></html>
      ERB
      'app/views/layouts/mailer.text.erb' => <<~ERB,
        <%= t("shop.title") %>
        <%= yield %>
      ERB
      'app/views/notifier/welcome.html.erb' => <<~ERB,
        <% cache "welcome" do %><p><%= t(".body", name: "Ada") %></p><% end %>
      ERB
      'app/views/notifier/welcome.text.erb' => <<~ERB,
        <%= t(".body", name: "Ada") %>
      ERB
      'app/views/layouts/application.html.erb' => <<~ERB,
        <!doctype html>
        <html><head><title>Shop</title></head><body><%= yield %></body></html>
      ERB
      'app/views/pages/formats.html.erb' => <<~ERB,
        <h1><%= t("shop.title") %></h1>
        <p id="date"><%= l(Date.new(2026, 12, 1), format: :long) %></p>
        <p id="time"><%= l(Time.utc(2026, 12, 1, 15, 4), format: "%a %b %d %I:%M %p") %></p>
        <p id="currency"><%= number_to_currency(1234.5) %></p>
        <p id="size"><%= number_to_human_size(1234) %></p>
        <p id="sentence"><%= %w[a b c].to_sentence %></p>
      ERB
      'app/views/pages/cached.html.erb' => <<~ERB,
        <% cache "title" do %><h1><%= t("shop.title") %></h1><% end %>
        <ul><%= render partial: "pages/item", collection: [1, 2], cached: true %></ul>
      ERB
      'app/views/pages/scripts.html.erb' => <<~ERB,
        <style>h1::after { content: "<%= t("shop.title") %>" }</style>
        <h1><%= t("shop.title") %></h1>
        <script>window.title = <%= raw t("shop.title").to_json %>;</script>
      ERB
      'app/views/pages/_item.html.erb' => <<~ERB,
        <li class="item"><%= t("shop.title") %> <%= item %></li>
      ERB
      'config.ru' => <<~RUBY
        require_relative "config/environment"
        run Rails.application
      RUBY
    }
  end

  def markers
    a = Autochthon::Annotator
    Regexp.union(a::OPEN, a::SEPARATOR, a::CLOSE, *a::DIGITS)
  end

  before(:all) do
    @root = RailsAppFixture.build(self.class.app_files)
    @pid, @url, @log = RailsAppFixture.serve(@root)
  end

  after(:all) do
    RailsAppFixture.stop(@pid) if @pid
    FileUtils.rm_rf(@root) if @root
  end

  def html_of(path)
    response = Net::HTTP.get_response(URI("#{@url}#{path}"))
    raise "GET #{path}: #{response.code}\n#{File.read(@log)}" unless response.is_a?(Net::HTTPOK)

    response.body.force_encoding(Encoding::UTF_8)
  end

  def get(path)
    response = Net::HTTP.get_response(URI("#{@url}#{path}"))
    raise "GET #{path}: #{response.code}\n#{File.read(@log)}" unless response.is_a?(Net::HTTPOK)

    response
  end

  def text_of(html, selector)
    Capybara.string(html).find(:css, selector).text
  end

  it 'formats dates, times and numbers in edit mode as it does normally' do
    expected = {'#date' => 'December 01, 2026', '#time' => 'Tue Dec 01 03:04 PM',
                '#currency' => '$1,234.50', '#size' => '1.21 KB', '#sentence' => 'a, b, and c'}

    edit_mode, normal = html_of('/formats'), html_of('/formats?visitor')

    expect(text_of(edit_mode, 'h1')).to match(markers) # edit mode is on
    expected.each do |selector, text|
      expect(text_of(edit_mode, selector)).to eq(text)
      expect(text_of(normal, selector)).to eq(text)
    end
  end

  context 'with fragment caching on' do
    let(:fragments) { File.join(@root, 'tmp/fragments') }

    def cached_files
      Dir.glob(File.join(fragments, '**/*')).select { |path| File.file?(path) }
    end

    before { FileUtils.rm_rf(fragments) }

    it 'does not serve an edit-mode request the fragments a normal request cached' do
      html_of('/cached?visitor')
      expect(cached_files.size).to eq(3) # the title and both items

      edit_mode = html_of('/cached')

      expect(text_of(edit_mode, 'h1')).to match(markers)
      Capybara.string(edit_mode).all(:css, 'li.item').each { |item| expect(item.text).to match(markers) }
    end

    it 'writes nothing to the fragment cache during an edit-mode request' do
      html_of('/cached')
      expect(cached_files).to be_empty

      normal = html_of('/cached?visitor')
      expect(normal).not_to match(markers)
      expect(cached_files.size).to eq(3)
    end
  end

  it 'strips the markers from <script> and <style> but keeps them in the text' do
    html = html_of('/scripts')

    expect(text_of(html, 'h1')).to match(markers)
    expect(html[%r{<style>.*?</style>}m]).to include('content: "Shop"')
    expect(html[%r{<script>window.title.*?</script>}m]).to eq('<script>window.title = "Shop";</script>')
  end

  {'/export.json' => '{"title":"Shop"}', '/export.csv' => "title\nShop\n",
   '/download' => 'Shop' * 10_000, '/live' => "Shop\n" * 3}.each do |path, body|
    it "leaves no markers in the non-HTML response of #{path}" do
      expect(get(path).body.force_encoding(Encoding::UTF_8)).to eq(body)
    end
  end

  context 'when a request sends mail' do
    let(:mails) { File.join(@root, 'tmp/mails') }

    before do
      FileUtils.rm_rf(mails)
      FileUtils.rm_rf(File.join(@root, 'tmp/fragments'))
    end

    def mail_to(address)
      Mail.new(File.binread(File.join(mails, address)))
    end

    def texts_of(mail)
      [mail.subject, *mail.all_parts.map(&:decoded)]
    end

    it 'renders the mail without markers, its cached fragments included' do
      edit_mode = html_of('/notify')
      html_of('/notify?visitor')

      expect(text_of(edit_mode, 'h1')).to match(markers) # edit mode is on
      %w[editor@example.com visitor@example.com].each do |address|
        mail = mail_to(address)
        expect(mail.subject).to eq('Welcome to the shop')
        expect(mail['X-Shop'].decoded).to eq('Shop')
        expect(mail.html_part.decoded).to include('<h1>Shop</h1>', '<p>Thanks for joining, Ada.</p>')
        expect(mail.text_part.decoded).to include("Shop\n", 'Thanks for joining, Ada.')
        texts_of(mail).each { |text| expect(text).not_to match(markers) }
      end
    end
  end
end
