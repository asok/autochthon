# frozen_string_literal: true

module Autochthon
  module Backend
    module FetchingAll
      include I18n::Backend::Flatten

      def all(locales = available_locales)
        locales.each_with_object([]) do |locale, out|
          flatten_keys(all_for_locale(locale), false) do |key, value|
            out << {key: key, value: value, locale: locale} if editable?(value)
          end
        end
      end

      def all_for_locale(locale)
        raise NotImplementedError
      end

      private

      # flatten_keys yields each intermediate Hash before its leaves; only the
      # leaves are translations. Procs (e.g. ActiveSupport's number.nth) are
      # code, not editable text, and key-value backends cannot store them.
      def editable?(value)
        !value.is_a?(Hash) && !value.is_a?(Proc)
      end
    end
  end
end
