# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autochthon::Annotator, with_backend: Autochthon::Backend::Simple, i18n_backend: :autochthon do
  before do
    I18n.backend.store_translations(:en, greeting: 'Hello, %{name}!', shop: {title: 'Shop'},
                                         day_names: %w[Sunday Monday])
    I18n.backend.store_translations(:pl, greeting: 'Cześć, %{name}!')
  end

  # Worked example of the encoding: OPEN, the id in binary (U+200B = 0,
  # U+200C = 1), SEPARATOR, the text, CLOSE.
  it 'wraps the text in invisible markers carrying the id' do
    expect(described_class.wrap(5, 'Hi')).to eq("\u2063\u200C\u200B\u200C\u2062Hi\u2064")
  end

  context 'while annotating a request' do
    let(:annotator) { described_class.new }

    def translate(...)
      described_class.annotating(annotator) { I18n.t(...) }
    end

    it 'wraps String results of I18n.t and records the key and locale under the id' do
      expect(translate('greeting', name: 'Ada')).to eq(described_class.wrap(1, 'Hello, Ada!'))
      expect(annotator.table).to eq('1' => {key: 'greeting', locale: 'en'})
    end

    it 'records the full key of a scoped lookup and the requested locale' do
      translate(:title, scope: :shop)
      translate(:greeting, locale: :pl, name: 'Ada')

      expect(annotator.table.values).to eq([{key: 'shop.title', locale: 'en'},
                                            {key: 'greeting', locale: 'pl'}])
    end

    it 'gives the same key and locale the same id' do
      first = translate('shop.title')
      expect(translate(:'shop.title')).to eq(first)
      expect(annotator.table.size).to eq(1)
    end

    it 'does not record the requested key for a value that came from a default' do
      expect(translate('missing', default: 'Fallback')).to eq('Fallback')
      expect(annotator.table).to be_empty
    end

    # I18n resolves a Symbol default with its own I18n.t call, so the text is
    # annotated with the key it came from.
    it 'records the key a Symbol default resolved to' do
      expect(translate('missing', default: :'shop.title')).to eq(described_class.wrap(1, 'Shop'))
      expect(annotator.table).to eq('1' => {key: 'shop.title', locale: 'en'})
    end

    it 'leaves non-String results alone' do
      expect(translate('day_names')).to eq(%w[Sunday Monday])
      expect(translate('shop')).to eq(title: 'Shop')
      expect(translate('missing', default: nil)).to be_nil
      expect(annotator.table).to be_empty
    end

    # Saving the text the proc returned would replace the proc with a String.
    it 'leaves the String a proc translation returns alone' do
      I18n.backend.store_translations(:en, shout: ->(_key, **) { 'HEY' })

      expect(translate('shout')).to eq('HEY')
      expect(annotator.table).to be_empty
    end

    # Its stored value is a Hash of plural forms, not the String picked.
    it 'leaves a pluralized result alone' do
      I18n.backend.store_translations(:en, apples: {one: 'one apple', other: '%{count} apples'})

      expect(translate('apples', count: 2)).to eq('2 apples')
      expect(annotator.table).to be_empty
    end

    # A Symbol value links to another key, which carries the text.
    it 'records a linked key once, under the key it links to' do
      I18n.backend.store_translations(:en, heading: :'shop.title')

      expect(translate('heading')).to eq(described_class.wrap(1, 'Shop'))
      expect(annotator.table).to eq('1' => {key: 'shop.title', locale: 'en'})
    end

    context 'on keys used as formats' do
      before do
        I18n.backend.store_translations(:en, date: {formats: {short: '%b %d'}}, time: {am: 'am'},
                                             number: {custom: {unit: 'B'}},
                                             i18n: {plural: {note: 'one/other'}},
                                             support: {array: {words_connector: ', '}})
      end

      it 'leaves date, time, number, i18n and support keys unannotated' do
        expect(translate('date.formats.short')).to eq('%b %d')
        expect(translate(:am, scope: :time)).to eq('am')
        expect(translate('number.custom.unit')).to eq('B')
        expect(translate('support.array.words_connector')).to eq(', ')
        expect(translate('i18n.plural.note')).to eq('one/other')
        expect(annotator.table).to be_empty
      end

      context 'with the skip list configured' do
        after { Autochthon.unannotated_keys = nil }

        it 'leaves keys matching added patterns unannotated' do
          Autochthon.unannotated_keys += %w[shop.*]

          expect(translate('shop.title')).to eq('Shop')
          expect(translate('date.formats.short')).to eq('%b %d')
          expect(annotator.table).to be_empty
        end

        it 'annotates keys the replaced list no longer matches' do
          Autochthon.unannotated_keys = %w[greeting]

          expect(translate('greeting', name: 'Ada')).to eq('Hello, Ada!')
          expect(translate('date.formats.short')).to eq(described_class.wrap(1, '%b %d'))
        end
      end
    end

    it 'annotates I18n.translate as well as I18n.t' do
      described_class.annotating(annotator) { I18n.translate('shop.title') }

      expect(annotator.table).to eq('1' => {key: 'shop.title', locale: 'en'})
    end

    it 'stops annotating once the block returns' do
      translate('shop.title')

      expect(I18n.t('shop.title')).to eq('Shop')
    end
  end

  it 'does not annotate outside a request' do
    expect(I18n.t('shop.title')).to eq('Shop')
  end

  it 'keeps annotations of concurrent requests apart' do
    mine = described_class.new
    described_class.annotating(mine) do
      Thread.new { I18n.t('shop.title') }.join
    end

    expect(mine.table).to be_empty
  end
end
