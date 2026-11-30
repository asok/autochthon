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

  it 'refuses to nest a translation under a String one, which would replace it' do
    post_json "/translations", {locale: 'en', key: 'greeting.hello.formal', value: 'Good day'}

    expect(last_response.status).to eq(422)
    expect(Autochthon.backend.translate(:en, 'greeting.hello')).to eq('Hello')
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

    {
      'an Array'   => ['calendar.day_names', %w[Sunday Monday]],
      'an Integer' => ['amount.precision', 3],
      'a boolean'  => ['amount.significant', true]
    }.each do |kind, (key, value)|
      it "refuses to overwrite #{kind} translation with 422, storing nothing" do
        post_json "/translations", {locale: 'en', key: key, value: 'SundayMonday'}

        expect(last_response.status).to eq(422)
        expect(last_response.content_type).to start_with('application/json')
        expect(JSON.parse(last_response.body)).to include('error' => a_string_including(key))
        expect(stored(key)).to eq(value)
      end
    end

    it 'refuses to overwrite a namespace with a String' do
      post_json "/translations", {locale: 'en', key: 'amount', value: 'oops'}

      expect(last_response.status).to eq(422)
      expect(stored('amount.precision')).to eq(3)
    end

    it 'refuses to nest a translation under a non-String value' do
      post_json "/translations", {locale: 'en', key: 'amount.precision.digits', value: 'oops'}

      expect(last_response.status).to eq(422)
      expect(stored('amount.precision')).to eq(3)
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
