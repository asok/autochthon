# frozen_string_literal: true

require 'spec_helper'
require 'net/http'
require_relative '../support/rails_app_fixture'

# What edit mode must not change on a Rails page (its own `bin/rails server`
# process, in development): formatted dates, times and numbers, and what the
# fragment cache holds for normal requests.
RSpec.describe 'Rendering a Rails page in edit mode' do
  def self.app_files
    {
      'config/environments/development.rb' => <<~RUBY,
        Rails.application.configure do
          config.action_controller.perform_caching = true
          config.cache_store = :file_store, Rails.root.join("tmp/fragments")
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
        end
      RUBY
      'config/locales/en.yml' => <<~YAML,
        en:
          shop:
            title: "Shop"
      YAML
      'app/controllers/application_controller.rb' => <<~RUBY,
        class ApplicationController < ActionController::Base
        end
      RUBY
      'app/controllers/pages_controller.rb' => <<~RUBY,
        class PagesController < ApplicationController
          def formats; end
          def cached; end
        end
      RUBY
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
end
