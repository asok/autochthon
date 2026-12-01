# frozen_string_literal: true

require "i18n"
require "autochthon/version"
require "autochthon/configuration"
require "autochthon/annotator"
require "autochthon/edit_mode"
require "autochthon/fragment_cache_bypass"
require "autochthon/unannotated_mail"
require "autochthon/marker_stripper"
require "autochthon/stripped_body"
require "autochthon/middleware"
require "autochthon/web"
require 'autochthon/engine'
require 'autochthon/backend/simple'
require 'autochthon/backend/active_record'
require 'autochthon/backend/redis'
