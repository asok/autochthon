# frozen_string_literal: true

require 'spec_helper'
require 'yaml'

RSpec.describe 'release workflow' do
  let(:workflow) do
    YAML.safe_load_file(File.expand_path('../../.github/workflows/release.yml', __dir__))
  end
  # YAML 1.1 reads the bare `on:` key as true.
  let(:trigger) { workflow.fetch(true) }
  let(:release) { workflow.dig('jobs', 'release') }

  it 'runs only when a v* tag is pushed' do
    expect(trigger).to eq('push' => { 'tags' => ['v*'] })
  end

  it 'publishes from the release environment with an OIDC token and no API key' do
    expect(release['environment']).to eq('release')
    expect(release['permissions']).to eq('contents' => 'write', 'id-token' => 'write')
    expect(release['steps'].map { |step| step['uses'] }).to include('rubygems/release-gem@v1')
    expect(workflow.to_s).not_to match(/RUBYGEMS_API_KEY|GEM_HOST_API_KEY|secrets\./)
  end

  it 'publishes only after the specs pass' do
    expect(release['needs']).to eq('test')
  end
end
