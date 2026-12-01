# frozen_string_literal: true

require 'openssl'
require 'rack'
require_relative 'annotator'
require_relative 'configuration'

module Autochthon
  # Decides, per request, whether the page is rendered for in-context editing.
  #
  # Editors turn edit mode on or off for their own browser with the admin
  # page's toggle, which sets a signed cookie (see .cookie). Edit mode needs
  # that cookie set to on, or, with no valid cookie, development (unless
  # Autochthon.edit_mode_in_development is false); and the authorize hook must
  # grant every request. A cookie set to off wins over the development default.
  module EditMode
    COOKIE = 'autochthon_edit_mode'
    STATES = {true => 'on', false => 'off'}.freeze

    # Needs a mount point, which serves the editor script and the API.
    def self.enabled_for?(request)
      return false if Autochthon.mount_point.nil?

      enabled = cookie_state(request)
      enabled = Environment.development? && Autochthon.edit_mode_in_development if enabled.nil?
      enabled && Autochthon.authorized?(request)
    end

    # The attributes of the cookie that turns edit mode on (or off) for the
    # browser making the request, for Rack::Utils.set_cookie_header; nil when
    # no secret is configured to sign it. Sent to every path of the app,
    # never to page script nor on cross-site subrequests.
    def self.cookie(enabled, request)
      state = STATES.fetch(enabled)
      signature = sign(state)
      return unless signature

      {value: "#{state}.#{signature}", path: '/', httponly: true, same_site: :lax, secure: request.ssl?}
    end

    # Whether a secret is configured to sign the cookie, so the toggle works.
    def self.toggleable?
      !secret.nil?
    end

    # Whether the request's cookie turns edit mode on (true) or off (false);
    # nil when it has none, or one that is unsigned or tampered with.
    def self.cookie_state(request)
      state, signature = request.cookies[COOKIE].to_s.split('.', 2)
      expected = sign(state) if STATES.value?(state)
      return unless expected && signature && Rack::Utils.secure_compare(expected, signature)

      state == STATES[true]
    end

    def self.sign(state)
      OpenSSL::HMAC.hexdigest('SHA256', secret, "#{COOKIE}=#{state}") if secret
    end

    # The configured secret; nil when unset or blank.
    def self.secret
      secret = Autochthon.edit_mode_secret
      secret unless secret.nil? || secret.empty?
    end
    private_class_method :cookie_state, :sign, :secret

    # Whether the current request is being rendered in edit mode (the
    # middleware is annotating its translations).
    def self.active?
      !Annotator.current.nil?
    end
  end
end
