# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Gemfile Rails selection' do
  let(:rails_components) { %w[activerecord railties actionmailer] }

  def dependencies(rails_version)
    previous = ENV['RAILS_VERSION']
    ENV['RAILS_VERSION'] = rails_version
    dsl = Bundler::Dsl.new
    dsl.eval_gemfile(File.expand_path('../Gemfile', __dir__))
    dsl.dependencies
  ensure
    ENV['RAILS_VERSION'] = previous
  end

  def activerecord_dependency(rails_version)
    dependencies(rails_version).find { |dependency| dependency.name == 'activerecord' }
  end

  it 'pins the Rails 8.1 line by default' do
    dependency = activerecord_dependency(nil)

    expect(dependency.requirement).to eq(Gem::Requirement.new('~> 8.1.0'))
    expect(dependency.source).to be_nil
  end

  it 'rejects a Rails line the gem does not target' do
    expect { dependencies('8.0') }.to raise_error(/RAILS_VERSION.*8\.1.*main/)
  end

  it 'tracks the rails/rails main branch when RAILS_VERSION=main' do
    source = activerecord_dependency('main').source

    expect(source.uri).to eq('https://github.com/rails/rails.git')
    expect(source.branch).to eq('main')
  end

  it 'moves every Rails component to main together' do
    sources = dependencies('main').select { |d| rails_components.include?(d.name) }.map(&:source)

    expect(sources.size).to eq(rails_components.size)
    expect(sources.map(&:branch)).to all(eq('main'))
  end
end
