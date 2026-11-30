# frozen_string_literal: true

require 'spec_helper'
require 'open3'
require 'rbconfig'

RSpec.describe 'The optional Redis backend' do
  let(:root) { File.expand_path('../..', __dir__) }

  it 'is not a runtime dependency of the gem' do
    spec = Dir.chdir(root) { Gem::Specification.load('autochthon.gemspec') }

    expect(spec.runtime_dependencies.map(&:name))
      .not_to include('redis', 'redis-client', 'redis-store', 'redis-i18n')
  end

  it 'lets autochthon load when the Redis gems are missing' do
    script = <<~RUBY
      module Kernel
        alias_method :__original_require, :require
        def require(name)
          raise LoadError, name if name.start_with?('redis', 'i18n/backend/redis')
          __original_require(name)
        end
      end
      require 'i18n'
      require 'autochthon'
      print defined?(Autochthon::Backend::Redis).inspect
    RUBY

    output, status = Open3.capture2e(RbConfig.ruby, '-I', File.join(root, 'lib'), '-e', script)

    expect(status).to be_success, output
    expect(output).to eq('nil')
  end
end
