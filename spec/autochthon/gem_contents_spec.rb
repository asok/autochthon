# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'autochthon gem contents' do
  let(:gemspec) do
    Dir.chdir(File.expand_path('../..', __dir__)) do
      Gem::Specification.load('autochthon.gemspec')
    end
  end
  let(:files) { gemspec.files }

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

  it 'ships the install generator and its templates' do
    expect(files).to include('lib/generators/autochthon/install/install_generator.rb',
                             'lib/generators/autochthon/install/templates/create_translations.rb.erb',
                             'lib/generators/autochthon/install/templates/initializer.rb.erb')
  end

  it 'is version 1.0.0' do
    expect(gemspec.version).to eq(Gem::Version.new('1.0.0'))
  end

  it 'ships the admin page view and the frozen JS bundle' do
    expect(files).to include('views/index.erb', 'public/bundle.js')
  end

  it 'keeps the backend gems and Rails optional' do
    expect(gemspec.runtime_dependencies.map(&:name))
      .not_to include('i18n-active_record', 'activerecord', 'redis-i18n', 'rails', 'railties')
  end
end
