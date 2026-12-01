# frozen_string_literal: true

module Autochthon
  class ConfigurationError < StandardError; end

  # The environment the host app runs in: Rails.env when Rails is loaded,
  # else RACK_ENV, defaulting to development.
  module Environment
    PERMISSIVE = %w[development test].freeze

    def self.name
      if defined?(::Rails) && ::Rails.respond_to?(:env)
        ::Rails.env.to_s
      else
        ENV["RACK_ENV"] || "development"
      end
    end

    def self.production?
      name == "production"
    end

    def self.development?
      name == "development"
    end

    # Development and test allow requests when no authorize hook is configured.
    def self.permissive?
      PERMISSIVE.include?(name)
    end
  end

  module Methods
    # Keys whose values code uses as formats rather than as text: I18n.l,
    # number helpers and Array#to_sentence read them, so in-context editing
    # leaves them unannotated.
    DEFAULT_UNANNOTATED_KEYS = %w[date.* time.* number.* i18n.* support.*].freeze

    attr_accessor :backend, :mount_point

    # Shell-style patterns (File.fnmatch?; * matches dots too) of full keys
    # that in-context editing never annotates. Extend with +=, or replace.
    attr_writer :unannotated_keys

    def unannotated_keys
      @unannotated_keys || DEFAULT_UNANNOTATED_KEYS
    end

    def unannotated_key?(full_key)
      unannotated_keys.any? { |pattern| File.fnmatch?(pattern, full_key) }
    end

    # A callable receiving the request; a truthy result grants access.
    attr_accessor :authorize

    def authorized?(request)
      return authorize.call(request) ? true : false if authorize

      Environment.permissive?
    end

    # Whether edit mode is on by default in development (for requests the
    # authorize hook grants). Set to false to start with it off, as in other
    # environments, until the admin page's toggle turns it on.
    attr_writer :edit_mode_in_development

    def edit_mode_in_development
      @edit_mode_in_development.nil? ? true : @edit_mode_in_development
    end

    # The secret that signs the edit-mode cookie. Under Rails it defaults to a
    # key derived from the app's secret_key_base; elsewhere it must be set.
    # With no secret the toggle is refused and no cookie enables edit mode.
    attr_writer :edit_mode_secret

    def edit_mode_secret
      @edit_mode_secret || rails_edit_mode_secret
    end

    def warn_if_unprotected
      return if authorize || Environment.permissive?

      message = "[autochthon] No Autochthon.authorize hook configured: every request " \
                "will get 403 in the #{Environment.name} environment. Set " \
                "Autochthon.authorize = ->(request) { ... } to grant access."
      if defined?(::Rails) && ::Rails.respond_to?(:logger) && ::Rails.logger
        ::Rails.logger.warn(message)
      else
        Kernel.warn(message)
      end
    end

    private

    def rails_edit_mode_secret
      return unless defined?(::Rails) && ::Rails.respond_to?(:application) && ::Rails.application

      ::Rails.application.key_generator.generate_key('autochthon edit mode', 64)
    rescue ArgumentError
      # No secret_key_base: fail closed.
      nil
    end
  end

  extend Methods
end
