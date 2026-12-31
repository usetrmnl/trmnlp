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
      set :status, {}
      set :config, {}
      set :problems, {}

      get '/api/models' do
        { 'v2' => 1, 'mini' => 2 }.map do |name, scale_factor|
          { name:, label: name.capitalize, width: 800 * scale_factor, height: 480 * scale_factor, scale_factor:,
            kind: 'trmnl', palette_ids: [name, 'color'] }
        end.to_json
      end

      get '/api/palettes' do
        [{ id: 'v2', name: 'Mono', grays: 2, framework_class: 'screen--1bit' },
         { id: 'mini', name: 'Four grays', grays: 4, framework_class: 'screen--2bit' },
         { id: 'color', name: 'Six colors', grays: 2, framework_class: 'screen--color-6a' }].to_json
      end

      get '/trmnl-picker.js' do
        content_type :js
        script = File.read(File.join(settings.public_folder, 'trmnl-picker.js'))
        "#{script}\nTRMNLPicker.API_BASE_URL = '';"
      end

      get '/workspace.js' do
        content_type :js
        script = File.read(File.join(settings.public_folder, 'workspace.js'))
        script.sub('SETTLE_TIMEOUT = 35000', 'SETTLE_TIMEOUT = 300')
      end

      get '/api/config' do
        { custom_fields: settings.fields, plugin_fields: [
          { keyname: 'counts', name: 'Counts', field_type: 'boolean' },
          { keyname: 'featured', name: 'Featured', field_type: 'select', options: %w[Latest Popular] },
          { keyname: 'show', name: 'Show', field_type: 'boolean' },
          { keyname: 'city', name: 'City', field_type: 'string', default: 'Paris' },
          { keyname: 'api_key', name: 'API key', field_type: 'string' }
        ] }.merge(settings.config).to_json
      end

      patch '/api/config' do
        settings.fields.merge!(JSON.parse(request.body.read).fetch('custom_fields')).compact!
        '{}'
      end

      get('/data') { { books: [{ title: 'Dune' }], token: 'private-value', monkey: 'George' }.to_json }
      get('/api/status') { { payload_size: 2048, transform_error: nil }.merge(settings.status).to_json }
      get('/overrides') { '[]' }
      get('/quadrant') { send_file File.join(settings.public_folder, 'workspace.html') }
      get('/live_reload') { status 204 }
      get '/render/:view.html' do
        problems = settings.problems.fetch(params[:view], [])
        next '<p>Preview</p>' if problems == :never_settles

        "<p>Preview</p><script>parent.postMessage({ trmnlpProblems: #{problems.to_json} }, '*')</script>"
      end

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
    @site.fields.replace('counts' => 'true', 'featured' => 'unlisted', 'hidden' => 'keep')
    @site.status.clear
    @site.problems.clear
    @site.config.replace(live_render: true, oauth: { configured: false, connected: false })
    @page.visit('/workspace.html')
    @page.find('#status', text: 'Ready')
  end

  # The picker remembers its device there.
  after { @page.execute_script('localStorage.clear()') }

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

  it 'shows a boolean that has no value as off, as TRMNL does' do
    @page.click_button('Custom fields')
    expect(@page).to have_unchecked_field('Show')
  end

  it 'saves a text field' do
    @page.click_button('Custom fields')
    @page.fill_in('City', with: 'Porto')
    apply
    expect(@site.fields['city']).to eq('Porto')
  end

  it 'shows the default of a text field that has no value' do
    @page.click_button('Custom fields')
    expect(@page).to have_field('City', with: 'Paris')
  end

  it 'masks a credential but lets it be edited' do
    @page.click_button('Custom fields')
    expect(@page).to have_field('API key', type: 'password')
  end

  it 'adds a field that settings.yml does not declare' do
    @page.click_button('Custom fields')
    @page.click_button('Add field')
    @page.fill_in('Field name', with: 'extra')
    @page.fill_in('Value', with: 'yes')
    apply
    expect(@site.fields['extra']).to eq('yes')
  end

  it 'refuses a new field with the name of another' do
    @page.click_button('Custom fields')
    @page.click_button('Add field')
    @page.fill_in('Field name', with: 'city')
    @page.click_button('Apply & reload')
    expect(@page.find('#fieldError')).to have_text('duplicate field name "city"')
  end

  it 'removes a field that settings.yml does not declare' do
    @page.click_button('Custom fields')
    @page.find('[aria-label="Remove hidden"]').click
    apply
    expect(@site.fields).not_to have_key('hidden')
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

  it 'shows a value whose name only contains the word key' do
    @page.click_button('Variables')
    expect(@page.find('#json')).to have_text('monkey: "George"')
  end

  it 'updates the palette when switching devices' do
    @page.find('#device').click
    @page.find('#picker .display-select', match: :first).click
    @page.find('[role=option]', text: 'Mini').click
    expect(@page).to have_css('#picker .display-select', text: 'Four grays')
  end

  it "gives the plugin the panel's own size in HTML and PNG, also in portrait, as TRMNL does" do
    @page.find('#device').click
    @page.find('#picker .display-select', match: :first).click
    @page.find('[role=option]', text: 'Mini').click
    @page.find('[data-orientation-toggle]').click
    @page.find('#display .close').click
    @page.find('#compare').click
    addresses = @page.all('#canvas iframe, #canvas img', count: 2).map { URI(it[:src]).query }
    expect(addresses).to all(include('width=1600&height=960', 'orientation=portrait'))
  end

  def select_palette(name)
    @page.all('#picker .display-select').last.click
    @page.find('[role=option]', text: name).click
  end

  it 'disables the grayscale checkbox on color screens' do
    @page.find('#device').click
    select_palette('Six colors')
    expect(@page).to have_unchecked_field('Grayscale HTML preview', disabled: true)
  end

  it 'restores the grayscale checkbox when returning to a monochrome screen' do
    @page.find('#device').click
    select_palette('Six colors')
    select_palette('Mono')
    expect(@page).to have_checked_field('Grayscale HTML preview', disabled: false)
  end

  it 'keeps grayscale off after a color palette if the user turned it off' do
    @page.find('#device').click
    @page.uncheck('Grayscale HTML preview')
    select_palette('Six colors')
    select_palette('Mono')
    expect(@page).to have_unchecked_field('Grayscale HTML preview', disabled: false)
  end

  { 'Mono' => 'grayscale(1)', 'Six colors' => 'none' }.each do |palette, filter|
    it "draws the HTML of the #{palette} palette with the filter #{filter}" do
      @page.find('#device').click
      select_palette(palette)
      expect(@page.evaluate_script("getComputedStyle(document.querySelector('#canvas iframe')).filter")).to eq(filter)
    end
  end

  it 'says that trmnlp serve has stopped' do
    @page.execute_script(<<~JS)
      const script = document.createElement('script');
      script.textContent = 'window.fetch = () => Promise.reject(new TypeError("NetworkError"))';
      document.head.append(script);
    JS
    @page.click_button('Render again')
    expect(@page).to have_css('#status:not(.ok)', text: 'Cannot reach trmnlp serve')
  end

  it 'resets orientation and theme together' do
    @page.find('#device').click
    @page.find('[data-orientation-toggle]').click
    @page.find('[data-dark-mode-toggle]').click
    @page.click_button('Reset appearance')
    expect(@page.find('#picker .row').text).to match(/Landscape\s+Light Mode/)
  end

  it 'opens one layout when the address names it' do
    @page.visit('/quadrant')
    expect(@page.all('.frame', minimum: 1).size).to eq(1)
  end

  it 'offers every theme and size the Framework has' do
    options = %w[theme scale text_scale].map do |id|
      @page.all("##{id} option", visible: :all).map(&:value).reject(&:empty?)
    end
    versions = TRMNLP::FrameworkVersion
    expect(options.map(&:sort)).to eq([versions::THEMES.keys, versions::SCALES, versions::TEXT_SCALES].map(&:sort))
  end

  context 'when the transform fails' do
    before do
      @site.status.replace(transform_error: '<b>KeyError</b>')
      @page.click_button('Render again')
    end

    it 'does not say Ready' do
      expect(@page).to have_css('#status:not(.ok)', text: 'Transform failed')
    end

    it 'shows the error as text' do
      expect(@page.find('#transformError')).to have_text('<b>KeyError</b>')
    end
  end

  { 2048 => 'ok', 90_000 => 'warn', 110_000 => 'over' }.each do |bytes, level|
    it "marks a payload of #{bytes} bytes as #{level}" do
      @site.status.replace(payload_size: bytes)
      @page.click_button('Render again')
      expect(@page).to have_css("#payload.#{level}", text: 'Payload: ')
    end
  end

  { false => ['Connect account', '/oauth/connect'],
    true => ['Disconnect', '/oauth/disconnect'] }.each do |connected, link|
    it "links to #{link.last} when OAuth is #{connected ? 'connected' : 'set up'}" do
      @site.config.replace(oauth: { configured: true, connected: })
      @page.visit('/workspace.html')
      expect(@page).to have_link(link.first, href: link.last)
    end
  end

  it 'says when live reload is off' do
    @site.config.replace(live_render: false)
    @page.visit('/workspace.html')
    expect(@page).to have_css('#live', text: 'Live reload off')
  end

  it 'has no problems button when nothing is wrong' do
    expect(@page).to have_no_button('problem')
  end

  context 'when a layout has problems' do
    before do
      @site.problems.replace('quadrant' => ['"Hello" past the title bar', '"<b>" is drawn on the screen'])
      @page.click_button('Render again')
    end

    it 'counts the screens in place of Ready' do
      expect(@page).to have_css('#status:not(.ok)', text: '1 of 4 has problems')
    end

    it 'marks the layout' do
      expect(@page.find('figure.problem figcaption')).to have_text('⚠ 2 · Quadrant')
    end

    it 'lists them as text' do
      @page.click_button('2 problems')
      expect(@page.all('#problemList > *').map(&:text))
        .to eq(['Quadrant', '"Hello" past the title bar', '"<b>" is drawn on the screen'])
    end

    it 'finds them on every device' do
      @page.click_button('Devices')
      expect(@page).to have_css('#status', text: '2 of 8 have problems')
    end
  end

  it 'marks a layout that never finishes drawing, and keeps its picture' do
    @site.problems.replace('quadrant' => :never_settles)
    @page.click_button('Render again')
    expect(@page).to have_css('figure.problem iframe[title="Quadrant"]').and have_button('1 problem')
  end

  context 'when it shows every device' do
    before do
      @page.click_button('Devices')
      @page.find('#status', text: 'Ready')
    end

    it 'draws color screens in color and gray screens in gray' do
      @page.find('#device').click
      select_palette('Six colors')
      filters = %w[V2 Mini].map { @page.find("[title='#{it} · Full']").style('filter')['filter'] }
      expect(filters).to eq(['none', 'grayscale(1)'])
    end

    it 'draws each layout on each TRMNL device' do
      names = %w[Mini V2].product(['Full', 'Half Vertical', 'Half Horizontal', 'Quadrant']).map { it.join(' · ') }
      expect(@page.all('figcaption', count: 8).map(&:text)).to match_array(names)
    end

    it 'draws each device in its palette with the most grays' do
      expect(@page.find('[title="Mini · Full"]')[:src]).to include('bit_depth=2')
    end

    it 'gives devices of different sizes the same width' do
      expect(@page.all('.frame', count: 8).first(2).map { it.rect.width }.uniq.size).to eq(1)
    end

    it 'keeps the color of a problem off the selected layout' do
      expect(@page.all('figcaption', count: 8).map { it.style('color') }.uniq.size).to eq(1)
    end

    it 'fits the columns in the window' do
      expect(@page.evaluate_script('document.querySelector("#viewport").scrollWidth <= innerWidth')).to be(true)
    end

    it 'scrolls sideways on a narrow window, to keep each column wide enough to read' do
      @page.execute_script("document.querySelector('#viewport').style.width = '300px'")
      expect(@page).to have_css('.frame[style*="width: 200px"]', count: 4)
    end

    it 'opens a screen on its own with a double-click' do
      @page.find('[aria-label="Select Mini · Quadrant"]').double_click
      expect(@page).to have_css('.frame', count: 1).and have_css('#model', text: 'Mini')
    end
  end
end
