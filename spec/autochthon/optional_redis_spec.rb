# frozen_string_literal: true

require 'spec_helper'
require 'open3'
require 'rbconfig'

RSpec.describe 'The optional Redis backend' do
  let(:root) { File.expand_path('../..', __dir__) }

  it 'lets autochthon load on its own when the Redis gems are missing' do
    script = <<~RUBY
      module Kernel
        alias_method :__original_require, :require
        def require(name)
          raise LoadError, name if name.start_with?('redis', 'i18n/backend/redis')
          __original_require(name)
        end
      end
      require 'autochthon'
      print defined?(Autochthon::Backend::Redis).inspect
    RUBY

    env = {'BUNDLE_GEMFILE' => File.join(root, 'Gemfile')}
    output, status = Open3.capture2e(env, RbConfig.ruby, '-rbundler/setup',
                                     '-I', File.join(root, 'lib'), '-e', script)

    expect(status).to be_success, output
    expect(output).to eq('nil')
  end
end
