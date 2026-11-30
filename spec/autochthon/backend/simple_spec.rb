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

  describe 'production guard' do
    it 'raises in production, pointing to the persistent backends' do
      with_rack_env('production') do
        expect { described_class.new }.
          to raise_error(Autochthon::ConfigurationError, /ActiveRecord.*Redis/)
      end
    end

    it 'does not raise in production with allow_in_production: true' do
      with_rack_env('production') do
        expect { described_class.new(allow_in_production: true) }.not_to raise_error
      end
    end

    it 'does not raise in development' do
      with_rack_env('development') do
        expect { described_class.new }.not_to raise_error
      end
    end
  end
end
