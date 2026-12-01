# frozen_string_literal: true

require 'autochthon/configuration'
require 'autochthon/backend/fetching_all'

module Autochthon
  module Backend
    class Simple
      include I18n::Backend::Simple::Implementation

      include FetchingAll

      PRODUCTION_MESSAGE =
        "Autochthon::Backend::Simple keeps translations in memory, per process, " \
        "so edits are lost on restart and not shared between processes. Use " \
        "Autochthon::Backend::ActiveRecord or Autochthon::Backend::Redis in " \
        "production, or pass allow_in_production: true to accept this " \
        "(e.g. a demo host running with the production environment)."

      def initialize(allow_in_production: false)
        if Environment.production? && !allow_in_production
          raise ConfigurationError, PRODUCTION_MESSAGE
        end

        super()
      end

      def all_for_locale(locale)
        translations(do_init: true).fetch(locale.to_sym, {})
      end
    end
  end
end
