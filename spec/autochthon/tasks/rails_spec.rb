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

    it 'imports into Redis when i18n-active_record is not installed',
       with_backend: Autochthon::Backend::Redis do
      hide_const('Autochthon::Backend::ActiveRecord')

      Rake::Task['autochthon:import'].invoke

      expect(Autochthon.backend.translate(:en, 'foo.a')).to eq('bar')
    end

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

        # A Redis backend is often the app's only I18n backend, so Rails
        # needs data like date.day_names copied too, though it is not editable.
        it 'imports non-String values, skipping Procs' do
          simple.store_translations(:en, {calendar: {day_names: %w[Sunday Monday],
                                                     precision: 3, rounded: true,
                                                     nth: ->(*) { 'th' }}})

          Rake::Task['autochthon:import'].invoke

          expect(Autochthon.backend.translate(:en, 'calendar.day_names')).to eq(%w[Sunday Monday])
          expect(Autochthon.backend.translate(:en, 'calendar.precision')).to eq(3)
          expect(Autochthon.backend.translate(:en, 'calendar.rounded')).to be(true)
          expect(Autochthon.backend.translate(:en, 'calendar.nth', default: nil)).to be_nil
        end
      end
    end
  end
end
