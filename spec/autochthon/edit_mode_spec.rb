# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autochthon::EditMode do
  let(:request) { Rack::Request.new(Rack::MockRequest.env_for('/')) }

  around do |example|
    mount_point, Autochthon.mount_point = Autochthon.mount_point, '/autochthon'
    example.run
  ensure
    Autochthon.mount_point = mount_point
    Autochthon.authorize = nil
  end

  it 'is on in development for authorized requests' do
    with_rack_env('development') { expect(described_class.enabled_for?(request)).to be(true) }
  end

  it 'is off for requests the authorize hook refuses' do
    Autochthon.authorize = ->(_request) { false }

    with_rack_env('development') { expect(described_class.enabled_for?(request)).to be(false) }
  end

  it 'passes the request to the authorize hook' do
    seen = nil
    Autochthon.authorize = ->(req) { seen = req }

    with_rack_env('development') { described_class.enabled_for?(request) }

    expect(seen).to be(request)
  end

  %w[test production].each do |env|
    it "is off in #{env}, even for authorized requests" do
      Autochthon.authorize = ->(_request) { true }

      with_rack_env(env) { expect(described_class.enabled_for?(request)).to be(false) }
    end
  end

  it 'is off when no mount point is configured, as the editor script has nowhere to come from' do
    Autochthon.mount_point = nil

    with_rack_env('development') { expect(described_class.enabled_for?(request)).to be(false) }
  end
end
