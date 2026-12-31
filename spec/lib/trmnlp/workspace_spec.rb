# frozen_string_literal: true

require 'spec_helper'
require 'capybara'
require 'capybara/rspec/matchers'
require 'chunky_png'
require 'sinatra/base'

RSpec.describe 'Preview workspace' do
  include Capybara::RSpecMatchers

  # Serve the workspace and picker unchanged except for pointing the picker at local device data.
  before(:context) do
    @site = Class.new(Sinatra::Base) do
      set :public_folder, File.expand_path('../../../web/public', __dir__)
      set :static, false
      set :fields, {}

      get '/api/models' do
        %w[v2 mini].map do |name|
          { name:, label: name.capitalize, width: 800, height: 480, scale_factor: 1, palette_ids: [name] }
        end.to_json
      end

      get '/api/palettes' do
        [{ id: 'v2', name: 'Mono', grays: 2, framework_class: 'screen--1bit' },
         { id: 'mini', name: 'Four grays', grays: 4, framework_class: 'screen--2bit' }].to_json
      end

      get '/trmnl-picker.js' do
        content_type :js
        script = File.read(File.join(settings.public_folder, 'trmnl-picker.js'))
        "#{script}\nTRMNLPicker.API_BASE_URL = '';"
      end

      get '/api/config' do
        { custom_fields: settings.fields, plugin_fields: [
          { keyname: 'counts', name: 'Counts', field_type: 'boolean' },
          { keyname: 'featured', name: 'Featured', field_type: 'select', options: %w[Latest Popular] },
          { keyname: 'show', name: 'Show', field_type: 'boolean' }
        ] }.to_json
      end

      patch '/api/config' do
        settings.fields.merge!(JSON.parse(request.body.read).fetch('custom_fields'))
        '{}'
      end

      get('/data') { { books: [{ title: 'Dune' }], token: 'private-value' }.to_json }
      get('/live_reload') { status 204 }
      get('/render/:view.html') { '<p>Preview</p>' }

      get '/render/:view.png' do
        content_type 'image/png'
        cache_control :public, max_age: 300
        width = settings.fields['featured'] == 'Popular' ? 2 : 1
        ChunkyPNG::Image.new(width, 1).to_blob
      end

      get('/:file') { Rack::Files.new(settings.public_folder).call(env) }
    end
    @page = Capybara::Session.new(:selenium_headless, @site)
  end

  after(:context) { @page&.driver&.quit }

  before do
    @site.fields = { 'counts' => 'true', 'featured' => 'unlisted', 'hidden' => 'keep' }
    @page.visit('/workspace.html')
    @page.find('#status', text: 'Ready')
  end

  def apply
    @page.click_button('Apply & reload')
    @page.find('#editor', visible: :hidden)
    @page.find('#status', text: 'Ready')
  end

  it 'displays the bundled TRMNL glyph in the header' do
    expect(@page.find('header img.brand[src="trmnl-glyph.svg"]').evaluate_script('this.naturalWidth')).to be_positive
  end

  it 'places both zoom presets below the incremental controls' do
    bottom = @page.find('#plus').rect.then { it.y + it.height }
    expect(%w[fit actual].map { @page.find("##{it}").rect.y }).to all(be >= bottom)
  end

  it 'fits all four frames in the preview after manual zoom' do
    5.times { @page.find('#plus').click }
    @page.click_button('Fit', exact: true)
    expect(@page.evaluate_script(<<~JS)).to be(true)
      (() => {
        const area = document.querySelector('#viewport').getBoundingClientRect();
        const frames = [...document.querySelectorAll('.frame')];
        return frames.length === 4 && frames.every(frame => {
          const rect = frame.getBoundingClientRect();
          return rect.left >= area.left && rect.right <= area.right &&
                 rect.top >= area.top && rect.bottom <= area.bottom;
        });
      })()
    JS
  end

  it 'enlarges a single quadrant beyond actual size when there is room' do
    @page.uncheck('Show all')
    @page.find('#actual').click
    width = @page.find('.frame').rect.width
    @page.click_button('Fit', exact: true)
    expect(@page.find('.frame').rect.width).to be > width
  end

  it 'saves an explicit false without replacing unknown options, unset fields or concurrent changes' do
    @page.click_button('Custom fields')
    @page.uncheck('Counts')
    @site.fields['hidden'] = 'updated'
    apply
    expect(@site.fields).to eq('counts' => 'false', 'featured' => 'unlisted', 'hidden' => 'updated')
  end

  it 'leaves a field alone after the user undoes an edit' do
    @page.click_button('Custom fields')
    @page.uncheck('Counts')
    @page.check('Counts')
    @site.fields['counts'] = 'false'
    apply
    expect(@site.fields['counts']).to eq('false')
  end

  it 'keeps the first option selectable when the stored option is unknown' do
    @page.click_button('Custom fields')
    @page.select('Latest', from: 'Featured')
    apply
    expect(@site.fields['featured']).to eq('Latest')
  end

  { 'png' => 4, 'compare' => 1 }.each do |mode, count|
    it "loads fresh images after applying a field in #{mode} mode" do
      @page.find("[data-mode='#{mode}']").click
      @page.find('#status', text: 'Ready')
      @page.click_button('Custom fields')
      @page.select('Popular', from: 'Featured')
      apply
      widths = @page.evaluate_script("Array.from(document.querySelectorAll('#canvas img'), img => img.naturalWidth)")
      expect(widths).to eq([2] * count)
    end
  end

  it 'opens nested matches in the variable tree' do
    @page.click_button('Variables')
    @page.find('#search').set('dune')
    expect(@page).to have_css('#json details[open] details[open] .variable', text: 'Dune')
  end

  it 'keeps masked values out of search results' do
    @page.click_button('Variables')
    @page.find('#search').set('private-value')
    expect(@page).to have_text('No matching variables')
  end

  it 'updates the palette when switching devices' do
    @page.find('#device').click
    @page.find('#picker .display-select', match: :first).click
    @page.find('[role=option]', text: 'Mini').click
    expect(@page).to have_css('#picker .display-select', text: 'Four grays')
  end

  it 'resets orientation and theme together' do
    @page.find('#device').click
    @page.find('[data-orientation-toggle]').click
    @page.find('[data-dark-mode-toggle]').click
    @page.click_button('Reset appearance')
    expect(@page.find('#picker .row').text).to match(/Landscape\s+Light Mode/)
  end
end
