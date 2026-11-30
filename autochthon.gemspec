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

  spec.files         = `git ls-files -z`.split("\x0").reject { |f| f.match(%r{^(test|spec|features)/}) }
  spec.bindir        = "exe"
  spec.executables   = spec.files.grep(%r{^exe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "sinatra", "~> 4.0"
  spec.add_dependency "i18n"
end
