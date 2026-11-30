# frozen_string_literal: true

require "rails/generators"
require "rails/generators/active_record/migration"

module Autochthon
  module Generators
    # `rails g autochthon:install`: sets up the ActiveRecord backend.
    # Rails only loads this file when the generator runs, so the gem itself
    # does not depend on Rails.
    class InstallGenerator < ::Rails::Generators::Base
      include ::ActiveRecord::Generators::Migration

      source_root File.expand_path("templates", __dir__)

      desc "Creates the translations table migration, an initializer and a route for Autochthon"

      def create_migration_file
        migration_template "create_translations.rb.erb", File.join(db_migrate_path, "create_translations.rb")
      end

      def create_initializer
        template "initializer.rb.erb", "config/initializers/autochthon.rb"
      end

      def mount_web
        route 'mount Autochthon::Web => Autochthon.mount_point, as: "autochthon"'
      end

      def show_next_steps
        say "\nNext: add `gem \"i18n-active_record\", \"~> 1.4\"` to your Gemfile (if missing), run `bin/rails db:migrate`, " \
            "then `bin/rails autochthon:import` to copy your YAML translations into the database."
      end
    end
  end
end
