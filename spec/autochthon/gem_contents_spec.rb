# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'autochthon gem contents' do
  let(:files) do
    Dir.chdir(File.expand_path('../..', __dir__)) do
      Gem::Specification.load('autochthon.gemspec').files
    end
  end

  it 'does not make the optional backend gems runtime dependencies' do
    runtime = Dir.chdir(File.expand_path('../..', __dir__)) do
      Gem::Specification.load('autochthon.gemspec').runtime_dependencies.map(&:name)
    end

    expect(runtime).not_to include('redis', 'redis-client', 'redis-store', 'redis-i18n',
                                   'activerecord', 'i18n-active_record')
  end

  it 'does not ship the legacy in-page editor assets' do
    expect(files.grep(%r{\Avendor/assets/})).to be_empty
  end
end
