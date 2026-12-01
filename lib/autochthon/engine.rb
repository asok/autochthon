# frozen_string_literal: true

module Autochthon
  class Engine < ::Rails::Engine
    isolate_namespace Autochthon

    rake_tasks do
      load 'autochthon/tasks/rails.rake'
    end

    # In-context editing; the middleware decides per request (EditMode)
    # whether to annotate the page, so it is installed in every environment.
    # Added from an initializer, after the middleware the app and other gems
    # (e.g. Devise's Warden::Manager) add when loaded, so it runs inside them
    # and the authorize hook can see what they put in the env.
    initializer 'autochthon.middleware' do |app|
      app.middleware.use Autochthon::Middleware
    end

    # Edit-mode requests bypass the fragment cache (FragmentCacheBypass).
    initializer 'autochthon.fragment_cache_bypass' do
      ActiveSupport.on_load(:action_controller) do
        prepend Autochthon::FragmentCacheBypass
      end
    end

    # Mailers render without markers (UnannotatedMail).
    initializer 'autochthon.unannotated_mail' do
      ActiveSupport.on_load(:action_mailer) do
        prepend Autochthon::UnannotatedMail
        ActionMailer::MessageDelivery.prepend(Autochthon::UnannotatedMail::Delivery)
      end
    end

    # Runs after config/initializers, where Autochthon.authorize and
    # Autochthon.edit_mode_secret are set.
    config.after_initialize do |app|
      Autochthon.warn_if_unprotected
      Autochthon.edit_mode_secret ||= app.key_generator.generate_key('autochthon edit mode', 64)
    end
  end
end if defined?(::Rails)
