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

        # Goes through Translation#value so booleans decode from their marker
        # characters; Proc rows are skipped rather than evaluated.
        def all_for_locale(locale)
          I18n::Backend::ActiveRecord::Translation
            .locale(locale)
            .reject(&:is_proc)
            .to_h { |translation| [translation.key, translation.value] }
        end
      end
    end
  end
rescue LoadError
end
