# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autochthon::Environment do
  around do |example|
    original = ENV["APP_ENV"]
    example.run
  ensure
    ENV["APP_ENV"] = original
  end

  it 'reads RACK_ENV when Rails is not loaded' do
    with_rack_env('production') { expect(described_class).to be_production }
    with_rack_env('development') { expect(described_class).not_to be_production }
  end

  it 'is not fooled into development by a stale APP_ENV' do
    ENV["APP_ENV"] = "development"

    with_rack_env('production') do
      expect(described_class).to be_production
      expect(described_class).not_to be_permissive
    end
  end
end
