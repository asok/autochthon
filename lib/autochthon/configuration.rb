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
    attr_accessor :backend, :mount_point

    # A callable receiving the request; a truthy result grants access.
    attr_accessor :authorize

    def authorized?(request)
      return authorize.call(request) ? true : false if authorize

      Environment.permissive?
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
  end

  extend Methods
end
