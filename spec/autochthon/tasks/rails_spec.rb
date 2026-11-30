# frozen_string_literal: true

require 'spec_helper'
require 'active_record'
require 'rake'
load 'autochthon/tasks/rails.rake'

RSpec.describe 'The tasks for rails' do
  before(:all) do
    Rake::Task.define_task(:environment) {}
  end

  describe '::import' do
    let!(:simple) { Autochthon::Backend::Simple.new }

    before do
      allow(Autochthon::Backend::Simple).to receive(:new) { simple }
      simple.store_translations(:en, {foo: {a: 'bar'}})
      simple.store_translations(:en, {baz: {b: 'bar'}})
      simple.store_translations(:pl, {foo: 'bar'})
    end
    after { Rake::Task['autochthon:import'].reenable }

    it 'reads the YAML files in any environment, production included',
       with_backend: Autochthon::Backend::Redis do
      Rake::Task['autochthon:import'].invoke

      expect(Autochthon::Backend::Simple).to have_received(:new).with(allow_in_production: true)
    end

    [
      Autochthon::Backend::ActiveRecord,
      Autochthon::Backend::Redis
    ].each do |backend|

      context("backend is #{backend.to_s}", with_backend: backend) do
        it 'imports translations from the Simple backend' do
          Rake::Task['autochthon:import'].invoke

          expect(Autochthon.backend.translate(:en, 'foo.a')).to eq('bar')
          expect(Autochthon.backend.translate(:en, 'baz.b')).to eq('bar')
          expect(Autochthon.backend.translate(:pl, 'foo')).to eq('bar')
        end
      end
    end
  end
end
