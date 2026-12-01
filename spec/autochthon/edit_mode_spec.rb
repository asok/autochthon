# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autochthon::EditMode do
  let(:secret) { 'a' * 64 }

  around do |example|
    mount_point, Autochthon.mount_point = Autochthon.mount_point, '/autochthon'
    Autochthon.edit_mode_secret = secret
    example.run
  ensure
    Autochthon.mount_point = mount_point
    Autochthon.authorize = nil
    Autochthon.edit_mode_secret = nil
    Autochthon.edit_mode_in_development = nil
  end

  def request_with(cookie_value = nil)
    env = Rack::MockRequest.env_for('/')
    env['HTTP_COOKIE'] = "#{described_class::COOKIE}=#{Rack::Utils.escape(cookie_value)}" if cookie_value
    Rack::Request.new(env)
  end

  # The cookie value the toggle sets, signed with the configured secret.
  def toggled(enabled)
    described_class.cookie(enabled, request_with).fetch(:value)
  end

  let(:request) { request_with }

  describe 'in development, with no cookie' do
    it 'is on for authorized requests' do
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

    it 'is off when the development default is disabled' do
      Autochthon.edit_mode_in_development = false

      with_rack_env('development') { expect(described_class.enabled_for?(request)).to be(false) }
    end
  end

  %w[test production].each do |env|
    it "is off in #{env} with no cookie, even for authorized requests" do
      Autochthon.authorize = ->(_request) { true }

      with_rack_env(env) { expect(described_class.enabled_for?(request)).to be(false) }
    end
  end

  it 'is off when no mount point is configured, as the editor script has nowhere to come from' do
    Autochthon.mount_point = nil

    with_rack_env('development') { expect(described_class.enabled_for?(request)).to be(false) }
  end

  describe 'toggled on (signed cookie)' do
    before { Autochthon.authorize = ->(req) { !req.params.key?('visitor') } }

    it 'is on in production for authorized requests' do
      with_rack_env('production') { expect(described_class.enabled_for?(request_with(toggled(true)))).to be(true) }
    end

    it 'is on in development even when the development default is disabled' do
      Autochthon.edit_mode_in_development = false

      with_rack_env('development') { expect(described_class.enabled_for?(request_with(toggled(true)))).to be(true) }
    end

    it 'is off for requests the authorize hook refuses' do
      request = request_with(toggled(true))
      request.update_param('visitor', '1')

      with_rack_env('production') { expect(described_class.enabled_for?(request)).to be(false) }
    end

    it 'is off when the value is unsigned' do
      with_rack_env('production') { expect(described_class.enabled_for?(request_with('on'))).to be(false) }
    end

    it 'is off when the value is tampered with' do
      tampered = toggled(false).sub(/\Aoff/, 'on')

      with_rack_env('production') { expect(described_class.enabled_for?(request_with(tampered))).to be(false) }
    end

    it 'is off when the cookie was signed with another secret' do
      value = toggled(true)
      Autochthon.edit_mode_secret = 'b' * 64

      with_rack_env('production') { expect(described_class.enabled_for?(request_with(value))).to be(false) }
    end

    it 'is off when no secret is configured (fails closed)' do
      value = toggled(true)
      Autochthon.edit_mode_secret = nil

      with_rack_env('production') { expect(described_class.enabled_for?(request_with(value))).to be(false) }
    end
  end

  describe 'toggled off (signed cookie)' do
    it 'overrides the development default' do
      with_rack_env('development') { expect(described_class.enabled_for?(request_with(toggled(false)))).to be(false) }
    end

    it 'leaves the development default on when tampered with, as if absent' do
      tampered = toggled(false).sub(/[0-9a-f]\z/) { |digit| digit == '0' ? '1' : '0' }

      with_rack_env('development') { expect(described_class.enabled_for?(request_with(tampered))).to be(true) }
    end
  end

  describe '.cookie' do
    it 'is a path-wide, HttpOnly, SameSite=Lax cookie' do
      expect(described_class.cookie(true, request)).to include(path: '/', httponly: true, same_site: :lax, secure: false)
    end

    it 'is Secure over https' do
      https = Rack::Request.new(Rack::MockRequest.env_for('https://example.org/'))

      expect(described_class.cookie(true, https)).to include(secure: true)
    end

    it 'is nil when no secret is configured' do
      Autochthon.edit_mode_secret = nil

      expect(described_class.cookie(true, request)).to be_nil
    end
  end
end
