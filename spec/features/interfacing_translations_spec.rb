# frozen_string_literal: true

require 'spec_helper'

[
  Autochthon::Backend::Simple,
  Autochthon::Backend::ActiveRecord,
  Autochthon::Backend::Redis
].each do |backend|
  RSpec.describe "Managing translations on the admin page (#{backend})",
                 type: :feature,
                 with_backend: backend,
                 js: true do

    def row(key, locale)
      find("//tbody/tr[td[@class='key']=#{key.inspect} and td[@class='locale']=#{locale.inspect}]")
    end

    def listed
      all(:css, 'tbody tr').map { |tr| tr.all(:css, 'td').first(3).map(&:text) }
    end

    before do
      Autochthon.backend.store_translations(:en, {baz: {b: 'bar', c: 'Welcome, %{name}'}})
      Autochthon.backend.store_translations(:pl, {baz: {b: 'Bar po polsku'}})

      visit '/?q=baz.'
      expect(page).to have_css('table')
    end

    it 'lists the translations' do
      expect(listed).to eq([
        ['baz.b', 'en', 'bar'],
        ['baz.b', 'pl', 'Bar po polsku'],
        ['baz.c', 'en', 'Welcome, %{name}']
      ])
    end

    it 'filters the translations by locale' do
      select 'pl', from: 'locale'

      expect(page).to have_current_path(/locale=pl/)
      expect(listed).to eq([['baz.b', 'pl', 'Bar po polsku']])
      expect(page).to have_select('locale', selected: 'pl')
    end

    it 'searches the translations by key or value' do
      fill_in 'q', with: 'POLSKU'
      click_button 'Filter'

      expect(page).to have_current_path(/q=POLSKU/)
      expect(listed).to eq([['baz.b', 'pl', 'Bar po polsku']])

      fill_in 'q', with: 'baz.c'
      click_button 'Filter'

      expect(listed).to eq([['baz.c', 'en', 'Welcome, %{name}']])
    end

    it 'edits a translation in the shared dialog and shows the saved value in its row' do
      row('baz.b', 'en').click_button('Edit')

      within(:css, 'dialog[open]') do
        expect(page).to have_css('[data-autochthon=key]', text: 'baz.b')
        expect(find(:css, 'textarea:enabled').value).to eq('bar') # enabled once loaded
        find(:css, 'textarea').set('<b>foo</b>')
        click_button 'Save'
      end

      expect(page).to have_no_css('dialog[open]')
      expect(row('baz.b', 'en')).to have_css('td.value', exact_text: '<b>foo</b>')
      expect(Autochthon.backend.translate(:en, 'baz.b')).to eq('<b>foo</b>')
      expect(Autochthon.backend.translate(:pl, 'baz.b')).to eq('Bar po polsku')
    end

    it 'saves and reloads the page, keeping the search and filter' do
      visit '/?q=baz.&locale=pl'
      row('baz.b', 'pl').click_button('Edit')

      within(:css, 'dialog[open]') do
        expect(find(:css, 'textarea:enabled').value).to eq('Bar po polsku')
        find(:css, 'textarea').set('Bar')
        click_button 'Save & reload'
      end

      expect(page).to have_no_css('dialog[open]')
      expect(listed).to eq([['baz.b', 'pl', 'Bar']])
      expect(page).to have_current_path('/?q=baz.&locale=pl')
    end

    it "lists a value's interpolation variables in the dialog" do
      row('baz.c', 'en').click_button('Edit')

      expect(page).to have_css('dialog[open] [data-autochthon=variables]', text: 'Variables: %{name}')
    end
  end
end
