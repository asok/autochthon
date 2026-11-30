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

      # I18n >= 1.0 yields every nested Hash on the way down to the leaves;
      # only the leaves are translations. Procs are code, not editable text.
      def editable?(value)
        !value.is_a?(Hash) && !value.is_a?(Proc)
      end
    end
  end
end
