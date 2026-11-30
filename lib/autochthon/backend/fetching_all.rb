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

      # Whether storing a String at key would only add or replace a String.
      # It would not when key, or a key above it, holds a non-String value
      # (an Array, Integer, boolean, Symbol or Proc), or when key is a
      # namespace with translations below it.
      def overwritable?(locale, key)
        key = key.to_s

        flatten_keys(all_for_locale(locale), false) do |stored_key, value|
          return false if in_the_way?(stored_key.to_s, value, key)
        end

        true
      end

      def all_for_locale(locale)
        raise NotImplementedError
      end

      private

      # A stored translation is in the way of writing `key` when the write would
      # replace or reshape it: it sits below `key` (key is a namespace), it is a
      # non-String at `key`, or it is a leaf above `key` that would become a Hash.
      def in_the_way?(stored_key, value, key)
        return true if nested_under?(stored_key, key)
        return false if value.nil?
        return !editable?(value) if stored_key == key

        nested_under?(key, stored_key) && !value.is_a?(Hash)
      end

      def nested_under?(key, ancestor)
        key.start_with?("#{ancestor}#{FLATTEN_SEPARATOR}")
      end

      # Only Strings are editable text. Arrays, Symbols, Numerics, booleans and
      # nil (e.g. date.day_names, number.format.precision) are data the admin
      # UI would corrupt by saving it back as a String.
      def editable?(value)
        value.is_a?(String)
      end
    end
  end
end
