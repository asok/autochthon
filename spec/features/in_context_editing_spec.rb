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
        end
      RUBY
      'config/locales/en.yml' => <<~YAML,
        en:
          shop:
            title: "Shop"
          greeting: "Hello, %{name}!"
          footer: "Made by %{name}"
      YAML
      'app/controllers/application_controller.rb' => <<~RUBY,
        class ApplicationController < ActionController::Base
        end
      RUBY
      'app/controllers/pages_controller.rb' => <<~RUBY,
        class PagesController < ApplicationController
          def show; end
        end
      RUBY
      'app/views/layouts/application.html.erb' => <<~ERB,
        <!doctype html>
        <html><head><title>Shop</title></head><body><%= yield %></body></html>
      ERB
      'app/views/pages/show.html.erb' => <<~ERB,
        <h1><%= t("shop.title") %></h1>
        <p id="greeting"><%= t("greeting", name: "Ada") %></p>
        <footer><%= t("footer", name: "Ada") %></footer>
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
      expect(find(:css, 'textarea').value).to eq('Hello, %{name}!')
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
      expect(find(:css, 'textarea').value).to eq('Made by %{name}')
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
end
