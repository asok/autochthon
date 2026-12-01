# frozen_string_literal: true

require_relative 'edit_mode'

module Autochthon
  # Prepended to Rails controllers (see Engine): during an edit-mode request
  # the controller reports caching as off, so the cache view helper, cached
  # collection rendering and read_fragment/write_fragment neither read nor
  # write the fragment cache. Annotated fragments never reach normal users,
  # and edit mode never shows a fragment cached without its markers.
  #
  # Chosen over an edit-mode cache-key namespace, which would double the cache.
  module FragmentCacheBypass
    def perform_caching
      EditMode.active? ? false : super
    end
  end
end
