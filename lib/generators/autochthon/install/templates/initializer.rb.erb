# frozen_string_literal: true

require "i18n/backend/active_record"

# Translations edited in Autochthon are stored in the `translations` table.
Autochthon.backend = Autochthon::Backend::ActiveRecord.new

# Database translations win; YAML files fill in keys not yet in the database
# (run `bin/rails autochthon:import` to copy them over).
I18n.backend = I18n::Backend::Chain.new(Autochthon.backend, I18n::Backend::Simple.new)

# Path the Autochthon web app is mounted at (see config/routes.rb).
Autochthon.mount_point = "/autochthon"

# Who may use Autochthon. The callable receives the Rack request; a truthy
# result grants access. Without it, every request outside development and
# test gets 403. For example, with Devise:
#
#   Autochthon.authorize = ->(request) { request.env["warden"]&.user&.admin? }
#
# Autochthon.authorize = ->(request) { false }
