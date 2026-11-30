# frozen_string_literal: true

module Autochthon
  module Backend
    module FetchingAll
      include I18n::Backend::Flatten

      # The editable translations: String leaves only.
      def all(locales = available_locales)
        leaves(locales).select { |translation| editable?(translation[:value]) }
      end

      # Every storable leaf, whatever its type: what autochthon:import copies,
      # since Rails needs data like date.day_names when the database or Redis
      # backend is the app's only I18n backend. Intermediate Hashes are not
      # leaves, and Procs are code that key-value backends cannot store.
      def leaves(locales = available_locales)
        locales.each_with_object([]) do |locale, out|
          flatten_keys(all_for_locale(locale), false) do |key, value|
            next if value.is_a?(Hash) || value.is_a?(Proc)

            out << {key: key, value: value, locale: locale}
          end
        end
      end

      def all_for_locale(locale)
        raise NotImplementedError
      end

      private

      # Only Strings are editable text. Arrays, Symbols, Numerics, booleans and
      # nil (e.g. date.day_names, number.format.precision) are data the admin
      # UI would corrupt by saving it back as a String.
      def editable?(value)
        value.is_a?(String)
      end
    end
  end
end
