# Changelog

## Unreleased (1.0.0)

### Removed

- The legacy in-page editor (right-click to fill missing translations, loaded with `//= require 'autochthon/application'`). It depended on Sprockets and jQuery, so it cannot work on a default Rails 8 app. Remove that `require` line from your JavaScript manifest when upgrading. In-context editing returns in 1.1.
