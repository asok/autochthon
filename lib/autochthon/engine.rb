# frozen_string_literal: true

module Autochthon
  class Engine < ::Rails::Engine
    isolate_namespace Autochthon

    rake_tasks do
      load 'autochthon/tasks/rails.rake'
    end

    # In-context editing; the middleware decides per request (EditMode)
    # whether to annotate the page, so it is installed in every environment.
    initializer 'autochthon.middleware' do |app|
      app.middleware.use Autochthon::Middleware
    end

    # Runs after config/initializers, where Autochthon.authorize is set.
    config.after_initialize do
      Autochthon.warn_if_unprotected
    end
  end
end if defined?(::Rails)
