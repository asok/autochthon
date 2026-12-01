# frozen_string_literal: true

require_relative "lib/autochthon/version"

Gem::Specification.new do |spec|
  spec.name          = "autochthon"
  spec.version       = Autochthon::VERSION
  spec.authors       = ["Adam Sokolnicki"]
  spec.email         = ["adam.sokolnicki@gmail.com"]

  spec.summary       = %q{Sinatra app for managing I18n translations}
  spec.description   = %q{Sinatra app for managing I18n translations stored in YAML files, database or Redis}
  spec.homepage      = "https://github.com/asok/autochthon"
  spec.license       = "MIT"

  spec.required_ruby_version = ">= 3.3"

  spec.metadata = {
    "source_code_uri" => "https://github.com/asok/autochthon",
    "changelog_uri"   => "https://github.com/asok/autochthon/blob/master/CHANGELOG.md"
  }

  # Only what the gem needs at runtime: code (incl. generator templates), the
  # admin page view with its stylesheet and script, the in-context editor
  # scripts, and the docs.
  spec.files = `git ls-files -z`.split("\x0").grep(
    %r{\A(lib/|views/|public/((admin|editor|dialog)\.js|admin\.css)\z|LICENSE\.txt\z|README\.md\z|CHANGELOG\.md\z)}
  )
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "sinatra", "~> 4.0"
  # Renders the admin views with HTML escaping on by default.
  spec.add_dependency "erubi", "~> 1.11"
  spec.add_dependency "i18n"
end
