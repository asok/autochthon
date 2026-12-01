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

  it 'is version 1.1.0' do
    expect(gemspec.version).to eq(Gem::Version.new('1.1.0'))
  end

  it 'ships a CHANGELOG entry for its version, with nothing left unreleased' do
    changelog = File.read(File.expand_path('../../CHANGELOG.md', __dir__))

    expect(changelog).to match(/^## #{Regexp.escape(gemspec.version.to_s)}( \(\d{4}-\d{2}-\d{2}\))?$/)
    expect(changelog).not_to match(/^## Unreleased/)
  end

  it 'ships the admin page view and its stylesheet and script' do
    expect(files).to include('views/index.erb', 'public/admin.css', 'public/admin.js')
  end

  it 'ships no prebuilt bundle and no JS toolchain' do
    expect(files).not_to include('public/bundle.js')
    expect(files.grep(%r{\Aweb/|package\.json|node_modules})).to be_empty
  end

  it 'renders its views with Erubi, which escapes HTML by default' do
    expect(gemspec.runtime_dependencies.map(&:name)).to include('erubi')
  end

  it 'ships the in-context editor scripts' do
    expect(files).to include('public/editor.js', 'public/dialog.js')
  end

  it 'ships only what the gem needs at runtime' do
    expect(files).to all(match(%r{\A(lib/|views/|public/((admin|editor|dialog)\.js|admin\.css)\z|LICENSE\.txt\z|README\.md\z|CHANGELOG\.md\z)}))
  end

  it 'links the source and the changelog on RubyGems.org' do
    expect(gemspec.metadata).to include(
      'source_code_uri' => 'https://github.com/asok/autochthon',
      'changelog_uri'   => 'https://github.com/asok/autochthon/blob/master/CHANGELOG.md'
    )
  end

  it 'keeps the backend gems and Rails optional' do
    expect(gemspec.runtime_dependencies.map(&:name))
      .not_to include('i18n-active_record', 'activerecord', 'redis-i18n', 'rails', 'railties')
  end
end
