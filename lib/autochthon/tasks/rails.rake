# frozen_string_literal: true

require 'autochthon/backend/active_record'

namespace :autochthon do
  desc "Reads all translations from yml files and inserts them into db"
  task import: :environment do
    # Only reads the YAML files, so the in-memory backend is fine in production.
    backend = Autochthon::Backend::Simple.new(allow_in_production: true)

    locales = (ENV['LOCALES'] || '').split(',')
    locales = backend.available_locales if locales.empty?

    fn = -> do
      backend.leaves(locales).each do |t|
        Autochthon.backend.store_translations(t[:locale], {t[:key] => t[:value]}, escape: false)
      end
    end

    if Autochthon.backend.is_a?(Autochthon::Backend::ActiveRecord)
      ActiveRecord::Base.transaction { fn.call }
    else
      fn.call
    end
  end
end
