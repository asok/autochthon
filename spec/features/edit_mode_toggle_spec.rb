# frozen_string_literal: true

require 'spec_helper'
require_relative '../support/rails_app_fixture'

# Drives a Rails app running in production (its own `bin/rails server`
# process) with headless Chrome: edit mode is off there until an editor turns
# it on for their browser from the admin page, and off again.
RSpec.describe 'Toggling edit mode from the admin page', type: :feature, js: true do
  def self.app_files
    {
      'config/initializers/autochthon.rb' => <<~RUBY,
        I18n.backend = Autochthon.backend = Autochthon::Backend::Simple.new(allow_in_production: true)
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
      ERB
      'config.ru' => <<~RUBY
        require_relative "config/environment"
        run Rails.application
      RUBY
    }
  end

  before(:all) do
    @root = RailsAppFixture.build(self.class.app_files)
    @pid, @url, @log = RailsAppFixture.serve(@root, env: 'production')
  end

  after(:all) do
    RailsAppFixture.stop(@pid) if @pid
    FileUtils.rm_rf(@root) if @root
  end

  # Capybara resets every session, cookies included, after each example.
  around do |example|
    app_host, run_server = Capybara.app_host, Capybara.run_server
    Capybara.app_host, Capybara.run_server = @url, false
    Capybara.using_session(:rails_app_production) { example.run }
  ensure
    Capybara.app_host, Capybara.run_server = app_host, run_server
  end

  def expect_edit_mode(on)
    if on
      expect(page).to have_css('h1[data-autochthon-key="shop.title"]', text: 'Shop')
      expect(page).to have_css('script[src="/autochthon/editor.js"]', visible: false)
    else
      expect(page).to have_css('h1', text: 'Shop')
      expect(page).to have_no_css('script#autochthon-keys', visible: false)
      expect(page).to have_no_css('h1[data-autochthon-key]')
    end
  end

  def toggle(label, to:)
    visit '/autochthon/'
    click_button label
    expect(page).to have_css('[data-autochthon="edit-mode"]', text: "Edit mode is #{to}")
  end

  it 'turns edit mode on for app pages in this browser, and off again' do
    visit '/'
    expect_edit_mode(false)

    visit '/autochthon/'
    expect(page).to have_css('[data-autochthon="edit-mode"]', text: 'Edit mode is off')
    toggle('Turn on', to: 'on')

    visit '/'
    expect_edit_mode(true)

    toggle('Turn off', to: 'off')

    visit '/'
    expect_edit_mode(false)
  end

  it 'shows the state the admin page loads with' do
    toggle('Turn on', to: 'on')

    visit '/autochthon/'
    expect(page).to have_css('[data-autochthon="edit-mode"]', text: 'Edit mode is on')
    expect(page).to have_button('Turn off')
  end

  it 'never enables edit mode for a request the authorize hook refuses, even with the cookie' do
    toggle('Turn on', to: 'on')

    visit '/?visitor'
    expect_edit_mode(false)
  end
end
