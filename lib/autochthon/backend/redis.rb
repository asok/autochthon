# frozen_string_literal: true

begin
  require 'i18n/backend/redis'

  module Autochthon
    module Backend
      class Redis < I18n::Backend::Redis
        include FetchingAll

        # Reads the stored values directly: translate throws on nil and false
        # values (redis-i18n treats them as missing).
        def all_for_locale(locale)
          keys = store.keys("#{locale}.*")
          return {} if keys.empty?

          main_keys = keys.map { |key| key[(locale.size + 1)..] }
          main_keys.zip(store.mget(*keys)).to_h
        end
      end
    end
  end
rescue LoadError
end
