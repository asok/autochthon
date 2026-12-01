# frozen_string_literal: true

require 'spec_helper'

RSpec.shared_examples_for :translations_endpoint do
  def translations
    get_json "/translations"
    JSON.parse(last_response.body)
  end

  before do
    Autochthon.backend.store_translations(:en, {greeting: {hello: 'Hello'}})
    Autochthon.backend.store_translations(:pl, {greeting: {hello: 'Cześć'}})
  end

  it 'lists the stored translations for every locale' do
    expect(translations).to include(
      {'key' => 'greeting.hello', 'value' => 'Hello', 'locale' => 'en'},
      {'key' => 'greeting.hello', 'value' => 'Cześć', 'locale' => 'pl'}
    )
  end

  it 'updates a translation so the next listing shows the new value' do
    post_json "/translations", {locale: 'en', key: 'greeting.hello', value: 'Hi'}

    expect(last_response).to be_ok
    expect(translations).to include(
      {'key' => 'greeting.hello', 'value' => 'Hi',    'locale' => 'en'},
      {'key' => 'greeting.hello', 'value' => 'Cześć', 'locale' => 'pl'}
    )
  end

  it 'creates a new key' do
    post_json "/translations", {locale: 'en', key: 'greeting.bye', value: 'Bye'}

    expect(last_response).to be_ok
    expect(translations).to include({'key' => 'greeting.bye', 'value' => 'Bye', 'locale' => 'en'})
  end

  it 'creates a key in a locale that has no translations yet' do
    post_json "/translations", {locale: 'de', key: 'greeting.hello', value: 'Hallo'}

    expect(last_response).to be_ok
    expect(translations).to include({'key' => 'greeting.hello', 'value' => 'Hallo', 'locale' => 'de'})
  end

  it 'looks up the raw stored value of a key, placeholders uninterpolated' do
    Autochthon.backend.store_translations(:en, {greeting: {named: 'Hello, %{name}!'}})

    fetch_json "/translations/lookup", locale: 'en', key: 'greeting.named'

    expect(JSON.parse(last_response.body))
      .to eq('key' => 'greeting.named', 'locale' => 'en', 'value' => 'Hello, %{name}!')
  end

  it 'looks up the value a POST just stored' do
    post_json "/translations", {locale: 'pl', key: 'greeting.hello', value: 'Witaj'}
    fetch_json "/translations/lookup", locale: 'pl', key: 'greeting.hello'

    expect(JSON.parse(last_response.body)).to include('value' => 'Witaj')
  end

  context 'with non-String translations stored' do
    def stored(key)
      Autochthon.backend.translate(:en, key)
    end

    before do
      Autochthon.backend.store_translations(:en, {calendar: {day_names: %w[Sunday Monday]},
                                                  amount: {precision: 3, significant: true}},
                                            escape: false)
    end

    it 'lists String translations only' do
      expect(translations.map { |t| t['value'] }).to all(be_a(String))
      expect(translations).to include({'key' => 'greeting.hello', 'value' => 'Hello', 'locale' => 'en'})
    end

    # The admin UI lists, and so edits, String translations only; the API does
    # not guard against a direct request overwriting a non-String value.
    it 'stores a String sent directly over a non-String translation' do
      post_json "/translations", {locale: 'en', key: 'amount.precision', value: 'three'}

      expect(last_response).to be_ok
      expect(stored('amount.precision')).to eq('three')
      expect(translations).to include({'key' => 'amount.precision', 'value' => 'three', 'locale' => 'en'})
    end

    it 'accepts the same key in a locale where it does not hold a non-String' do
      post_json "/translations", {locale: 'pl', key: 'amount.precision', value: 'trzy'}

      expect(last_response).to be_ok
      expect(translations).to include({'key' => 'amount.precision', 'value' => 'trzy', 'locale' => 'pl'})
    end
  end
end

RSpec.describe "Autochthon::Web on the Simple backend",
               with_backend: Autochthon::Backend::Simple do
  it_behaves_like :translations_endpoint
end

RSpec.describe "Autochthon::Web on the ActiveRecord backend",
               with_backend: Autochthon::Backend::ActiveRecord do
  it_behaves_like :translations_endpoint
end

RSpec.describe "Autochthon::Web on the Redis backend",
               with_backend: Autochthon::Backend::Redis do
  it_behaves_like :translations_endpoint

  it 'persists an update in Redis, visible to a fresh backend instance' do
    post_json "/translations", {locale: 'en', key: 'farewell', value: 'Bye'}

    expect(new_redis_backend.translate(:en, 'farewell')).to eq('Bye')
  end
end
