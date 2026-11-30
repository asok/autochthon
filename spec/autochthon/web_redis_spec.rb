# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "Autochthon::Web mounted on the Redis backend",
               with_backend: Autochthon::Backend::Redis do
  def translations
    get_json "/translations"
    JSON.parse(last_response.body)
  end

  before do
    Autochthon.backend.store_translations(:en, {greeting: {hello: 'Hello'}})
    Autochthon.backend.store_translations(:pl, {greeting: {hello: 'Cześć'}})
  end

  it 'lists the translations stored in Redis for every locale' do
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

  it 'persists an update in Redis, visible to a fresh backend instance' do
    post_json "/translations", {locale: 'en', key: 'farewell', value: 'Bye'}

    fresh = Autochthon::Backend::Redis.new(db: ENV['TEST_REDIS_DB'] || 15)
    expect(fresh.translate(:en, 'farewell')).to eq('Bye')
  end
end
