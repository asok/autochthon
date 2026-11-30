# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autochthon::Backend::Redis,
               with_backend: Autochthon::Backend::Redis do
  it{ should be_a(I18n::Backend::Redis) }

  include_examples :fetching_all_translations

  describe '#store_translations' do
    let(:other_process) { described_class.new(db: ENV['TEST_REDIS_DB'] || 15) }

    it 'persists the translation in Redis for other backend instances' do
      Autochthon.backend.store_translations(:en, {foo: {a: 'bar'}})

      expect(other_process.translate(:en, 'foo.a')).to eq('bar')
      expect(other_process.all).to eq([key: :"foo.a", value: "bar", locale: :en])
    end

    it 'overwrites an existing translation' do
      Autochthon.backend.store_translations(:en, {foo: 'bar'})
      Autochthon.backend.store_translations(:en, {foo: 'baz'})

      expect(other_process.all).to eq([key: :foo, value: "baz", locale: :en])
    end
  end

  describe '#all_for_locale' do
    it 'does not mix in locales sharing a prefix' do
      Autochthon.backend.store_translations(:en, {foo: 'bar'})
      Autochthon.backend.store_translations(:'en-GB', {foo: 'baz'})

      expect(Autochthon.backend.all([:en])).to eq([key: :foo, value: "bar", locale: :en])
    end
  end
end
