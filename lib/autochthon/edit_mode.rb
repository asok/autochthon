# frozen_string_literal: true

require_relative 'configuration'

module Autochthon
  # Decides, per request, whether the page is rendered for in-context editing.
  module EditMode
    # On by default in development for requests the authorize hook grants.
    # Needs a mount point, which serves the editor script and the API.
    def self.enabled_for?(request)
      Environment.development? && !Autochthon.mount_point.nil? && Autochthon.authorized?(request)
    end
  end
end
