# frozen_string_literal: true

require 'spec_helper'
require_relative '../support/rails_app_fixture'

# Drives a Rails app running in development (its own `bin/rails server`
# process) with headless Chrome: the page is annotated, the editor script
# picks up the translations, and the dialog edits them.
RSpec.describe 'Editing translations in context on a Rails page', type: :feature, js: true do
  def self.app_files
    {
      'config/initializers/autochthon.rb' => <<~RUBY,
        I18n.backend = Autochthon.backend = Autochthon::Backend::Simple.new
        Autochthon.mount_point = "/autochthon"
        # Stands in for a real check: ?visitor marks a request as not an editor.
        Autochthon.authorize = ->(request) { !request.params.key?("visitor") }
      RUBY
      'config/routes.rb' => <<~RUBY,
        Rails.application.routes.draw do
          mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"
          root "pages#show"
          get "brand", to: "pages#brand"
        end
      RUBY
      'config/locales/en.yml' => <<~YAML,
        en:
          shop:
            title: "Shop"
          greeting: "Hello, %{name}!"
          footer: "Made by %{name}"
          page_title: "Shop | Home"
          search:
            placeholder: "Search the shop"
            submit: "Search"
            help: "Type a product name"
          logo:
            alt: "Shop logo"
          sort:
            newest: "Newest first"
          brand: "Acme"
          notice: "Free shipping"
          promo: "Sale today"
          lines_html: "First<br>Second"
          badge_html: "<b>New</b>"
          price: "%<amount>.2f each"
      YAML
      'app/controllers/application_controller.rb' => <<~RUBY,
        class ApplicationController < ActionController::Base
        end
      RUBY
      'app/controllers/pages_controller.rb' => <<~RUBY,
        class PagesController < ApplicationController
          def show; end
          def brand; end
        end
      RUBY
      'app/views/layouts/application.html.erb' => <<~ERB,
        <!doctype html>
        <html><head><title><%= content_for?(:title) ? yield(:title) : t("page_title") %></title><%= yield(:head) %></head><body><%= yield %></body></html>
      ERB
      'app/views/pages/show.html.erb' => <<~ERB,
        <h1><%= t("shop.title") %></h1>
        <p id="greeting"><%= t("greeting", name: "Ada") %></p>
        <footer><%= t("footer", name: "Ada") %></footer>
        <nav id="plain">Not translated</nav>
        <form action="/" onsubmit="return false">
          <img id="logo" alt="<%= t("logo.alt") %>" src="data:image/gif;base64,R0lGODlhAQABAAAAACw=" width="20" height="20">
          <input id="search" name="q" placeholder="<%= t("search.placeholder") %>" title="<%= t("search.help") %>">
          <input id="submit" type="submit" value="<%= t("search.submit") %>">
          <select id="sort" name="sort">
            <option value="new"><%= t("sort.newest") %></option>
            <option value="old">Oldest first</option>
          </select>
        </form>
      ERB
      # Shows "brand" in text (alone and inside a sentence), an attribute, an
      # <option>, the page <title> and a <meta>.
      'app/views/pages/brand.html.erb' => <<~ERB,
        <% content_for :title, t("brand") %>
        <% content_for :head do %><meta name="description" content="<%= t("brand") %> online"><% end %>
        <h1><%= t("brand") %></h1>
        <p id="tagline">Welcome to <%= t("brand") %> today</p>
        <a id="home" href="/brand" title="<%= t("brand") %>">Home</a>
        <select id="shops"><option><%= t("brand") %></option></select>
        <p id="notice"><%= t("notice", name: "Ada") %></p>
        <p id="promo"><%= t("promo") %></p>
        <p id="lines"><%= t("lines_html") %></p>
        <p id="badge"><%= t("badge_html") %></p>
        <p id="price"><%= t("price", amount: 2) %></p>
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

  # A session of its own: Capybara pools sessions by driver and app, and one
  # created without a server would be reused by specs that need it.
  around do |example|
    app_host, run_server = Capybara.app_host, Capybara.run_server
    Capybara.app_host, Capybara.run_server = @url, false
    Capybara.using_session(:rails_app) { example.run }
  ensure
    Capybara.app_host, Capybara.run_server = app_host, run_server
  end

  # The dialog's value once loaded: it opens with the textarea empty and
  # disabled, and fills it in when the lookup answers. Waits for that, rather
  # than read the textarea while the lookup may still be in flight.
  def loaded_value
    find(:css, 'textarea:enabled').value
  end

  def text_of(selector)
    page.evaluate_script("document.querySelector(#{selector.to_json}).textContent")
  end

  it 'injects the key table and the editor script into the page' do
    visit '/'

    expect(page).to have_css('script#autochthon-keys[type="application/json"]', visible: false)
    expect(page).to have_css('script[src="/autochthon/editor.js"]', visible: false)
    expect(page).to have_css('script[src="/autochthon/dialog.js"]', visible: false)
  end

  it 'leaves no markers in the visible text once the script has run' do
    visit '/'

    expect(page).to have_css('h1[data-autochthon-key]')
    expect(text_of('h1')).to eq('Shop')
    expect(text_of('#greeting')).to eq('Hello, Ada!')
    expect(text_of('body')).not_to match(markers)
  end

  it 'opens the dialog with the key and the raw value of the clicked text' do
    visit '/'
    find(:css, '#greeting').click

    within(:css, 'dialog[open]') do
      expect(page).to have_css('[data-autochthon="key"]', text: 'greeting')
      expect(page).to have_css('[data-autochthon="locale"]', text: 'en')
      expect(loaded_value).to eq('Hello, %{name}!')
      expect(page).to have_link(href: '/autochthon/')
    end
  end

  it 'closes the dialog on Cancel, changing nothing' do
    visit '/'
    find(:css, 'h1').click
    within(:css, 'dialog[open]') { click_button 'Cancel' }

    expect(page).to have_no_css('dialog[open]')
    expect(text_of('h1')).to eq('Shop')
  end

  it 'saves the new value and shows it after the reload' do
    visit '/'
    find(:css, 'footer').click
    within(:css, 'dialog[open]') do
      expect(loaded_value).to eq('Made by %{name}')
      find(:css, 'textarea').set('Made with care by %{name}')
      click_button 'Save & reload'
    end

    expect(page).to have_css('footer', text: 'Made with care by Ada')
    expect(page).to have_no_css('dialog[open]')
  end

  it 'gives unauthorized requests neither markers nor the script' do
    visit '/?visitor'

    expect(page).to have_css('h1', text: 'Shop')
    expect(page).to have_no_css('script#autochthon-keys', visible: false)
    expect(page).to have_no_css('script[src="/autochthon/editor.js"]', visible: false)
    expect(page.html).not_to match(markers)
  end

  def attribute_of(selector, name)
    page.evaluate_script("document.querySelector(#{selector.to_json}).getAttribute(#{name.to_json})")
  end

  def title_of_document
    page.evaluate_script('document.title')
  end

  # Right-clicks the element and picks the translation from Autochthon's menu.
  def edit_from_menu(selector, key)
    find(:css, selector).right_click
    within(:css, '[data-autochthon="menu"]') { find(:css, 'button', text: key).click }
  end

  def save_in_dialog(key:, from:, to:)
    within(:css, 'dialog[open]') do
      expect(page).to have_css('[data-autochthon="key"]', text: key)
      expect(loaded_value).to eq(from)
      find(:css, 'textarea').set(to)
      click_button 'Save & reload'
    end
    expect(page).to have_no_css('dialog[open]')
  end

  {
    'placeholder' => ['#search', 'search.placeholder', 'Search the shop', 'Find a product'],
    'title' => ['#search', 'search.help', 'Type a product name', 'Type any product name'],
    'alt' => ['#logo', 'logo.alt', 'Shop logo', 'The shop logo'],
    'value' => ['#submit', 'search.submit', 'Search', 'Go']
  }.each do |attribute, (selector, key, from, to)|
    it "edits a translated #{attribute} attribute from the element's context menu" do
      visit '/'
      expect(page).to have_css("#{selector}[data-autochthon-attributes~=#{attribute}]")
      expect(attribute_of(selector, attribute)).to eq(from)

      edit_from_menu(selector, key)
      save_in_dialog(key: key, from: from, to: to)

      expect(page).to have_css("#{selector}[data-autochthon-attributes~=#{attribute}]")
      expect(attribute_of(selector, attribute)).to eq(to)
    end
  end

  it 'edits the page title from the context menu of any translated element' do
    visit '/'
    expect(page).to have_css('h1[data-autochthon-key]')
    expect(title_of_document).to eq('Shop | Home')

    edit_from_menu('h1', 'page_title')
    save_in_dialog(key: 'page_title', from: 'Shop | Home', to: 'Shop | Welcome')

    expect(page).to have_css('h1[data-autochthon-key]')
    expect(title_of_document).to eq('Shop | Welcome')
  end

  it "edits an option's text from its select's context menu" do
    visit '/'
    expect(page).to have_css('option[data-autochthon-key="sort.newest"]', visible: false)

    edit_from_menu('#sort', 'sort.newest')
    save_in_dialog(key: 'sort.newest', from: 'Newest first', to: 'Latest first')

    expect(page).to have_select('sort', options: ['Latest first', 'Oldest first'])
  end

  it 'leaves no markers in attributes, the page title or option text once the script has run' do
    visit '/'

    expect(page).to have_css('#search[data-autochthon-attributes]')
    expect(page.evaluate_script('document.documentElement.outerHTML')).not_to match(markers)
  end

  it "leaves Shift+right-click to the browser's own menu" do
    visit '/'
    expect(page).to have_css('h1[data-autochthon-key]')

    find(:css, 'h1').right_click(:shift)
    expect(page).to have_no_css('[data-autochthon="menu"]:not([hidden])')
    find(:css, 'h1').right_click
    expect(page).to have_css('[data-autochthon="menu"]:not([hidden])')
  end

  it "leaves the browser's own menu on elements that show no translation" do
    visit '/'
    expect(page).to have_css('h1[data-autochthon-key]')

    find(:css, '#plain').right_click
    expect(page).to have_no_css('[data-autochthon="menu"]:not([hidden])')
  end

  it 'closes the menu on Escape' do
    visit '/'
    find(:css, '#logo').right_click
    expect(page).to have_css('[data-autochthon="menu"]:not([hidden])')

    find(:css, 'body').send_keys(:escape)
    expect(page).to have_no_css('[data-autochthon="menu"]:not([hidden])')
  end

  describe 'plain Save' do
    def mark_window
      page.execute_script('window.autochthonNotReloaded = true')
    end

    def not_reloaded?
      page.evaluate_script('window.autochthonNotReloaded === true')
    end

    def save(selector, key:, from:, to:)
      find(:css, selector).click
      within(:css, 'dialog[open]') do
        expect(page).to have_css('[data-autochthon="key"]', text: key)
        expect(loaded_value).to eq(from)
        find(:css, 'textarea').set(to)
        click_button 'Save', exact: true
      end
      expect(page).to have_no_css('dialog[open]')
    end

    def meta_description
      page.evaluate_script('document.querySelector("meta[name=description]").content')
    end

    it 'updates every occurrence of a plain value in place, as text, without a reload' do
      visit '/brand'
      expect(page).to have_css('h1[data-autochthon-key="brand"]')
      mark_window

      save('h1', key: 'brand', from: 'Acme', to: 'Tom & Jerry <3')

      expect(text_of('h1')).to eq('Tom & Jerry <3')
      expect(text_of('#tagline')).to eq('Welcome to Tom & Jerry <3 today')
      expect(attribute_of('#home', 'title')).to eq('Tom & Jerry <3')
      expect(text_of('#shops option')).to eq('Tom & Jerry <3')
      expect(title_of_document).to eq('Tom & Jerry <3')
      expect(meta_description).to eq('Tom & Jerry <3 online')
      expect(page).to have_no_css('[data-autochthon-stale]')
      expect(not_reloaded?).to be(true)

      visit '/brand'
      expect(page).to have_css('h1[data-autochthon-key]', text: 'Tom & Jerry <3')
    end

    it 'persists a value with interpolation, marking its elements stale and leaving them as they were' do
      visit '/brand'
      expect(page).to have_css('#notice[data-autochthon-key]')
      mark_window

      save('#notice', key: 'notice', from: 'Free shipping', to: 'Free shipping for %{name}')

      expect(text_of('#notice')).to eq('Free shipping')
      expect(page).to have_css('#notice[data-autochthon-stale]')
      expect(page).to have_css('[data-autochthon="stale-notice"]', text: 'Reload to see changes')
      expect(not_reloaded?).to be(true)

      visit '/brand'
      expect(page).to have_css('#notice[data-autochthon-key]', text: 'Free shipping for Ada')
    end

    it 'persists a value with HTML, marking its elements stale and never parsing it' do
      visit '/brand'
      expect(page).to have_css('#promo[data-autochthon-key]')

      save('#promo', key: 'promo', from: 'Sale today', to: '<b>Sale</b> today')

      expect(text_of('#promo')).to eq('Sale today')
      expect(page).to have_no_css('#promo b')
      expect(page).to have_css('#promo[data-autochthon-stale]')
      expect(page).to have_css('[data-autochthon="stale-notice"]', text: 'Reload to see changes')

      visit '/brand'
      expect(page).to have_css('#promo[data-autochthon-key]', text: '<b>Sale</b> today')
      expect(page).to have_no_css('#promo b')
    end

    it 'marks stale a value rendered with HTML before, rather than leave its markup behind' do
      visit '/brand'
      expect(page).to have_css('#lines[data-autochthon-key]')

      save('#lines', key: 'lines_html', from: 'First<br>Second', to: 'One line')

      expect(text_of('#lines')).to eq('FirstSecond')
      expect(page).to have_css('#lines br')
      expect(page).to have_css('#lines[data-autochthon-stale]')
    end

    it 'marks stale a value whose text sat in an element of its own' do
      visit '/brand'
      expect(page).to have_css('#badge b[data-autochthon-key]')

      save('#badge b', key: 'badge_html', from: '<b>New</b>', to: 'Fresh')

      expect(text_of('#badge')).to eq('New')
      expect(page).to have_css('#badge b[data-autochthon-stale]')
    end
  end

  it "lists the value's interpolation variables in the dialog" do
    visit '/'
    find(:css, '#greeting').click

    within(:css, 'dialog[open]') do
      expect(loaded_value).to eq('Hello, %{name}!')
      expect(page).to have_css('[data-autochthon="variables"] code', exact_text: '%{name}')
      click_button 'Cancel'
    end

    find(:css, 'h1').click
    within(:css, 'dialog[open]') do
      expect(loaded_value).to eq('Shop')
      expect(page).to have_no_css('[data-autochthon="variables"]')
    end
  end

  it 'lists formatted interpolation variables with their format' do
    visit '/brand'
    find(:css, '#price').click

    within(:css, 'dialog[open]') do
      expect(loaded_value).to eq('%<amount>.2f each')
      expect(page).to have_css('[data-autochthon="variables"] code', exact_text: '%<amount>.2f')
    end
  end
end
