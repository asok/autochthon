# frozen_string_literal: true

require 'autochthon/backend/fetching_all'

begin
  require 'i18n/backend/active_record'

  module Autochthon
    module Backend
      class ActiveRecord
        include I18n::Backend::ActiveRecord::Implementation

        include FetchingAll

        # i18n-active_record >= 1.0 reads its settings from `self.class.config`;
        # share the gem's own configuration rather than keeping a separate one.
        def self.config
          I18n::Backend::ActiveRecord.config
        end

        def all_for_locale(locale)
          Hash[I18n::Backend::ActiveRecord::Translation
                 .where(locale: locale)
                 .pluck(:key, :value)]
        end
      end
    end
  end
rescue LoadError
end
