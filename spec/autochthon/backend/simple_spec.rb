# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autochthon::Backend::Simple,
               with_backend: Autochthon::Backend::Simple do
  it{ should be_a(I18n::Backend::Simple::Implementation) }

  describe '#all' do
    include_examples :fetching_all_translations

    it 'skips Proc translations, which are code rather than editable text' do
      subject.store_translations(:en, {number: {nth: {ordinals: ->(*) { 'th' }}}})
      subject.store_translations(:en, {number: {unit: 'Byte'}})

      expect(subject.all([:en])).not_to include(a_hash_including(key: :"number.nth.ordinals"))
      expect(subject.all([:en])).to include(key: :"number.unit", value: 'Byte', locale: :en)
    end
  end
end
