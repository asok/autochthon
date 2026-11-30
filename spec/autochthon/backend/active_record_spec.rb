# frozen_string_literal: true

require 'spec_helper'
require 'autochthon/backend/active_record'

RSpec.describe Autochthon::Backend::ActiveRecord,
               with_backend: Autochthon::Backend::ActiveRecord do
  it{ should be_a(I18n::Backend::ActiveRecord::Implementation) }

  describe '#all', translations_table: true do
    include_examples :fetching_all_translations

    it 'skips Proc rows, which hold code rather than editable text' do
      # Rows written by other tools or by 0.x may hold procs as source code.
      I18n::Backend::ActiveRecord::Translation.create!(
        locale: 'en', key: 'number.nth.ordinals', value: '->(*) { "th" }', is_proc: true
      )

      expect(subject.all([:en])).to eq([])
    end
  end
end
