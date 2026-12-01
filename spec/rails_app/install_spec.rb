# frozen_string_literal: true

require "spec_helper"
require_relative "../support/rails_app_fixture"

# Installs Autochthon in a throwaway Rails app with `rails g autochthon:install`
# and exercises the mounted app with the ActiveRecord backend.
RSpec.describe "Installing Autochthon in a Rails app" do
  def rails(*args)
    RailsAppFixture.rails(@root, *args)
  end

  def runner(code)
    rails("runner", code)
  end

  def read(path)
    File.read(File.join(@root, path))
  end

  before(:all) do
    @root = RailsAppFixture.build

    @generator_output = rails("generate", "autochthon:install")
  end

  after(:all) { FileUtils.rm_rf(@root) }

  describe "rails g autochthon:install" do
    it "writes a migration versioned for the app's Rails version" do
      migrations = Dir[File.join(@root, "db/migrate/*_create_translations.rb")]

      expect(migrations.size).to eq(1)
      expect(File.read(migrations.first))
        .to include("class CreateTranslations < ActiveRecord::Migration[#{ActiveRecord::Migration.current_version}]")
    end

    it "writes an initializer that sets the backend and the mount point" do
      initializer = read("config/initializers/autochthon.rb")

      expect(initializer).to include("Autochthon.backend = Autochthon::Backend::ActiveRecord.new")
      expect(initializer).to include('Autochthon.mount_point = "/autochthon"')
    end

    it "shows how to configure the authorize hook required outside development" do
      expect(read("config/initializers/autochthon.rb"))
        .to include("Autochthon.authorize = ->(request)")
    end

    it "mounts the web app at the mount point" do
      expect(read("config/routes.rb"))
        .to include('mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"')
    end
  end

  context "after migrating" do
    before(:all) { rails("db:migrate") }

    it "lists and updates translations through the mounted app" do
      out = runner(<<~RUBY)
        session = Rack::MockRequest.new(Rails.application)
        env = {"HTTP_HOST" => "localhost", "CONTENT_TYPE" => "application/json"}

        posted = session.post("/autochthon/translations",
                              env.merge("HTTP_ORIGIN" => "http://localhost",
                                        input: {locale: "en", key: "shop.title", value: "<b>Shop</b>"}.to_json))
        listed = JSON.parse(session.get("/autochthon/translations", env).body)

        puts({post_status: posted.status, listed: listed, translated: I18n.t("shop.title"),
              stored: I18n::Backend::ActiveRecord::Translation.where(key: "shop.title").pluck(:value)}.to_json)
      RUBY
      result = JSON.parse(out.lines.last)

      expect(result["post_status"]).to eq(200)
      expect(result["listed"]).to include("locale" => "en", "key" => "shop.title", "value" => "<b>Shop</b>")
      expect(result["translated"]).to eq("<b>Shop</b>")
      expect(result["stored"]).to eq(["<b>Shop</b>"])
    end

    it "keeps serving YAML translations that have not been imported" do
      expect(runner('puts I18n.t("greeting")').lines.last.chomp).to eq("Hello from YAML")
    end

    it "copies YAML translations into the database with autochthon:import" do
      rails("autochthon:import", "LOCALES=en")

      stored = runner(<<~RUBY).lines.last.chomp
        puts I18n::Backend::ActiveRecord::Translation.find_by(locale: "en", key: "greeting")&.value
      RUBY
      expect(stored).to eq("Hello from YAML")
    end
  end

  describe "rake tasks" do
    it "offers autochthon:import but no longer autochthon:create" do
      tasks = rails("-T", "autochthon")

      expect(tasks).to include("autochthon:import")
      expect(tasks).not_to include("autochthon:create")
    end
  end
end
