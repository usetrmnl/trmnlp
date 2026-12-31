# frozen_string_literal: true

require 'spec_helper'
require 'chunky_png'
require 'rack/test'
require 'net/http'
require 'trmnlp/testing/asset_cache'

# `app.rb` is loaded lazily by commands/serve.rb. Load it here so we can
# spec the routes without booting the full Sinatra reloader.
require 'trmnlp/app'
require 'trmnlp/browser_pool'
require 'trmnlp/firefox_driver'

require 'fileutils'
require 'tmpdir'
require 'yaml'

RSpec.describe TRMNLP::App do
  include Rack::Test::Methods

  let(:fixtures_root) { File.expand_path('../../fixtures', __dir__) }
  let(:context) do
    ctx = TRMNLP::Context.new(fixtures_root)
    # Avoid hitting the real network or filewatcher loop during specs.
    allow(ctx.poller).to receive(:poll_data)
    allow(ctx.config.project).to receive(:live_render?).and_return(false)
    ctx
  end

  before do
    # Sinatra caches one prototype instance class-wide; without reset
    # the let(:context) from the first example would be re-used by the
    # rest, masking call assertions.
    described_class.instance_variable_set(:@prototype, nil)
    described_class.set(:context, context)
    described_class.set(:browser_pool, instance_double(TRMNLP::BrowserPool))
    described_class.set(:asset_cache, TRMNLP::Testing::AssetCache.new(dir: Dir.mktmpdir('trmnlp-assets-')))
    # Sinatra 4 ships host_authorization on by default; the test client
    # sends Host: example.org which isn't on the allow-list. Permit all
    # hosts in specs.
    described_class.set(:host_authorization, permitted_hosts: [])
  end

  def app = described_class

  describe 'GET /render/:view.png with a palette TRMNL does not have' do
    before do
      allow(TRMNLP::Testing::DeviceModels).to receive(:palettes).and_return([{ 'id' => 'bw', 'grays' => 2 }])
      get '/render/full.png?palette=nope'
    end

    it 'refuses the render' do
      expect(last_response.status).to eq(400)
    end

    it 'names the palettes TRMNL has' do
      expect(last_response.body).to eq('Unknown palette "nope"; known: bw')
    end

    it 'answers in plain text, so a script in the address does not run' do
      expect(last_response.media_type).to eq('text/plain')
    end
  end

  describe 'GET /render/:view.html with a script in the markup or its data' do
    it 'keeps the page apart from the preview, whose data holds environment values' do
      get '/render/full.html'

      expect(last_response.headers['content-security-policy']).to eq('sandbox allow-scripts')
    end
  end

  describe 'GET /render/:view.html with a script in screen_classes' do
    it 'escapes it' do
      get '/render/full.html', screen_classes: '"><script>alert(1)</script>'

      expect(last_response.body).to include('<div class="&quot;&gt;&lt;script&gt;alert(1)&lt;/script&gt;')
    end
  end

  describe 'GET /render/:view.html with asset overrides' do
    let(:project_dir) { Dir.mktmpdir('trmnlp-preview-assets-') }
    let(:context) { TRMNLP::Context.new(project_dir).tap { allow(it.poller).to receive(:poll_data) } }
    let(:source) { 'https://assets.example.test/logo.svg' }
    let(:cache) { TRMNLP::Testing::AssetCache.new(dir: File.join(project_dir, 'cache')).start }

    before do
      FileUtils.mkdir_p(File.join(project_dir, 'src'))
      File.write(File.join(project_dir, '.trmnlp.yml'), { 'asset_overrides' => { source => 'logo.svg' } }.to_yaml)
      File.write(File.join(project_dir, 'logo.svg'), '<svg>first</svg>')
      File.write(File.join(project_dir, 'src', 'settings.yml'), "framework_version: '#{TRMNLP::FrameworkVersion.latest}'\n")
      File.write(File.join(project_dir, 'src', 'full.liquid'), %(<img src="#{source}">))
      context.config.project.reload!
      WebMock.disable_net_connect!(allow_localhost: true)
      described_class.set(:asset_cache, cache)
    end

    after do
      cache.stop
      FileUtils.remove_entry(project_dir)
    end

    def overridden_path
      get '/render/full.html'
      last_response.body[/<img src="([^"]+)/, 1]
    end

    it 'points the live preview at its own address, so a browser outside the machine or container reaches it' do
      expect(overridden_path).to start_with('/overrides/')
    end

    it 'serves the override from its own address' do
      get overridden_path
      expect(last_response).to have_attributes(body: '<svg>first</svg>', content_type: 'image/svg+xml')
    end

    it 'serves a changed local file on the next request' do
      path = overridden_path
      File.write(File.join(project_dir, 'logo.svg'), '<svg>changed</svg>')
      get path
      expect(last_response.body).to eq('<svg>changed</svg>')
    end

    it 'lists the overrides it served, so the preview can ask for changes' do
      path = overridden_path
      2.times { get path }
      get '/overrides'
      expect(JSON.parse(last_response.body)).to eq([path])
    end

    it 'leaves the Framework links of the live preview alone' do
      File.write(File.join(project_dir, 'src', 'full.liquid'),
                 %(<img src="#{source}"><link href="https://trmnl.com/css/3.4.2/plugins.css">))
      get '/render/full.html'
      expect(last_response.body).to include('href="https://trmnl.com/css/3.4.2/plugins.css"')
    end
  end

  describe 'GET /data' do
    it 'returns user_data as pretty JSON with default device dims' do
      get '/data'

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body.dig('trmnl', 'device', 'width')).to eq(800)
      expect(body.dig('trmnl', 'device', 'height')).to eq(480)
    end

    it 'honors width and height query params (issue #94)' do
      get '/data?width=400&height=240'

      body = JSON.parse(last_response.body)
      expect(body.dig('trmnl', 'device', 'width')).to eq(400)
      expect(body.dig('trmnl', 'device', 'height')).to eq(240)
    end
  end

  describe 'the preview page' do
    %w[/ /full /half_horizontal /half_vertical /quadrant].each do |path|
      it "opens the workspace at #{path}" do
        get path

        expect(last_response.body).to include('src="workspace.js"')
      end
    end
  end

  describe 'GET /data for a third-party plugin' do
    let(:third_party_markup) do
      instance_double(TRMNLP::ThirdPartyMarkup, preview_merge_variables: { 'team' => 'Porto' }, refresh: nil)
    end

    before { allow(context).to receive(:third_party_markup).and_return(third_party_markup) }

    it 'returns the merge variables the plugin answered with' do
      get '/data'

      expect(JSON.parse(last_response.body)).to eq('team' => 'Porto')
    end

    it 'asks the plugin again on a page load' do
      get '/full'

      expect(third_party_markup).to have_received(:refresh)
    end

    it 'asks the plugin again on a poll' do
      get '/poll'

      expect(third_party_markup).to have_received(:refresh)
    end
  end

  describe 'a transform that fails on one device' do
    before do
      allow(context.config.plugin).to receive(:transforms_on_render?).and_return(true)
      allow(context.user_data_assembler).to receive(:call) do |device:, &on_failure|
        on_failure.call('KeyError: </script>') if device['model'] == 'og_png'
        {}
      end
    end

    it 'is a problem of the pages of that device only' do
      pages = %w[og_png v2].map { |model| get('/render/full.html', model:, revision: '1').body }
      expect(pages.map { it.include?('Transform failed: KeyError: \\u003c/script>') }).to eq([true, false])
    end

    it 'is in the status of that device only' do
      statuses = %w[og_png v2].map { |model| JSON.parse(get('/api/status', model:, revision: '1').body) }
      expect(statuses.map { it['transform_error'] }).to eq(['KeyError: </script>', nil])
    end
  end

  describe 'GET /data' do
    it 'reads new data in the middle of a draw, such as a webhook post' do
      allow(context.user_data_assembler).to receive(:call).and_return({ 'count' => 1 }, { 'count' => 2 })
      get '/api/status', revision: '1'
      expect(JSON.parse(get('/data', revision: '1').body)).to eq('count' => 2)
    end
  end

  describe 'the layouts of one draw' do
    it 'share one run of the transform, also when the page looks for changed files between them' do
      allow(context.paths).to receive(:template).and_return(Pathname(File::NULL))
      allow(context.user_data_assembler).to receive(:call).and_call_original
      TRMNLP::Screen.names.each do |view|
        get "/render/#{view}.html", revision: '1'
        get '/overrides'
      end

      expect(context.user_data_assembler).to have_received(:call).once
    end
  end

  describe 'GET /api/status' do
    def status
      get '/api/status'
      JSON.parse(last_response.body)
    end

    it 'measures the payload as compact JSON, as TRMNL does' do
      allow(context.user_data_assembler).to receive(:call).and_return({ 'k' => 'small' })

      expect(status['payload_size']).to eq('{"k":"small"}'.bytesize)
    end

    it 'reports a transform that failed on a webhook post' do
      allow(context.config.plugin).to receive(:transforms_on_render?).and_return(false)
      allow(context.transform_pipeline).to receive(:error).and_return('KeyError: nope')

      expect(status['transform_error']).to eq('KeyError: nope')
    end
  end

  describe 'GET /render/:view.html on a device the Framework scales' do
    let(:project_dir) { Dir.mktmpdir('trmnlp-live-preview-') }
    let(:context) { TRMNLP::Context.new(project_dir).tap { allow(it.poller).to receive(:poll_data) } }
    let(:pool) { TRMNLP::BrowserPool.new(driver_factory: TRMNLP::FirefoxDriver.method(:build), max_size: 1) }
    let(:screenshot) { TRMNLP::Screenshot.new(pool:) }
    let(:device) { { width: 1872, height: 1404, screen_classes: 'screen screen--4bit screen--v2 screen--lg' } }
    # serve's preview frame has the device's CSS size.
    let(:frame) { [1040, 780] }
    let(:shown) { '[...document.querySelectorAll(".view")].map((view) => view.innerText).join()' }
    let(:rows) { (1..20).map { "<tr><td><span class='label'>Row #{it}</span></td></tr>" }.join }
    let(:table) { %(<table class="table" data-table-limit="true"><tbody>#{rows}</tbody></table>) }
    let(:clamp) { %(<div style="width: 200px"><span class="description" data-clamp="2">#{'word ' * 60}</span></div>) }

    after do
      pool.shutdown
      FileUtils.remove_entry(project_dir)
    end

    def preview(markup)
      FileUtils.mkdir_p(File.join(project_dir, 'src'))
      File.write(File.join(project_dir, '.trmnlp.yml'), '{}')
      File.write(File.join(project_dir, 'src', 'settings.yml'), "framework_version: '#{TRMNLP::FrameworkVersion.latest}'\n")
      File.write(File.join(project_dir, 'src', 'full.liquid'), %(<div class="layout">#{markup}</div>))
      get '/render/full.html', device
      last_response.body
    end

    # The page as a device shows it: laid out unscaled for good, where its scripts measure the CSS size.
    def unscaled(page)
      html = page.sub('</head>', '<style>.trmnl .screen { --pixel-ratio: 1 !important; }</style></head>')
      pool.with_driver do |driver|
        screenshot.show(driver, html, device[:width], device[:height])
        driver.execute_script("return #{shown}")
      end
    end

    def in_browser(page)
      pool.with_driver do |driver|
        screenshot.show(driver, '<html></html>', *frame)
        driver.navigate.to('about:blank')
        driver.execute_script('document.open(); document.write(arguments[0]); document.close();', page)
        Selenium::WebDriver::Wait.new(timeout: 20).until { driver.execute_script("return !document.getElementById('trmnlp-layout-pass')") }
        yield driver
      end
    end

    it 'limits a table to the rows the device shows' do
      page = preview(table)
      expect(in_browser(page) { it.execute_script("return #{shown}") }).to eq(unscaled(page))
    end

    it 'clamps text to the lines the device shows' do
      page = preview(clamp)
      expect(in_browser(page) { it.execute_script("return #{shown}") }).to eq(unscaled(page))
    end

    it 'shows the screen at its CSS size, the size of the preview frame' do
      width = 'return document.querySelector(".screen").getBoundingClientRect().width'
      expect(in_browser(preview(table)) { it.execute_script(width) }).to eq(1040)
    end

    { 'text its box cuts' => ['<div style="height: 10px; overflow: hidden"><span class="value">Cut</span></div>',
                              '"Cut" past the edge of the box that holds it'],
      'a value that is missing' => ['<span class="title">NaN</span>',
                                    '"NaN" is drawn on the screen'] }.each do |name, (markup, problem)|
      it "tells the preview about #{name}" do
        listener = '<script>addEventListener("message", (event) => { reported = event.data.trmnlpProblems })</script>'
        page = preview(listener + markup)
        expect(in_browser(page) { |driver| driver.execute_script('return window.reported') }).to eq([problem])
      end
    end

    it 'captures the whole screen of a turned device' do
      described_class.set(:browser_pool, pool)
      preview(table)
      get '/render/full.png', device.merge(orientation: 'portrait')
      expect(ChunkyPNG::Image.from_blob(last_response.body).then { [it.width, it.height] }).to eq([1404, 1872])
    end

    context 'when the recipe lays the TRMNL Frame out at half size and draws it at twice the size' do
      let(:device) { { width: 2560, height: 1440, screen_classes: 'screen screen--color-6a screen--frame screen--md' } }
      let(:frame) { [2560, 1440] }
      let(:half_size) do
        '<style>.trmnl .screen.screen--frame { --screen-w: 1280px; --screen-h: 720px; --pixel-ratio: 2; }</style>'
      end

      it 'draws the screen at the recipe\'s scale, filling the preview frame' do
        size = 'const box = document.querySelector(".screen").getBoundingClientRect(); return [box.width, box.height]'
        expect(in_browser(preview(half_size + table)) { it.execute_script(size) }).to eq([2560, 1440])
      end
    end
  end

  describe 'GET /poll' do
    it 'triggers a poll and redirects back' do
      get '/poll', {}, { 'HTTP_REFERER' => '/full' }

      expect(last_response.status).to eq(302)
      expect(context.poller).to have_received(:poll_data).at_least(:once)
    end
  end

  describe 'GET /oauth/connect' do
    context 'when oauth is configured' do
      before do
        allow(context.oauth_session).to receive_messages(configured?: true, pkce?: false)
        allow(context.oauth_session).to receive(:authorize_url)
          .and_return('https://provider.test/authorize?state=x')
      end

      it 'redirects to the provider authorize url' do
        get '/oauth/connect'

        expect(last_response.headers['Location']).to eq('https://provider.test/authorize?state=x')
      end

      it 'derives the callback redirect_uri from the request' do
        get '/oauth/connect'

        expect(context.oauth_session).to have_received(:authorize_url)
          .with(hash_including(redirect_uri: 'http://example.org/oauth/callback'))
      end
    end

    context 'with a PKCE provider' do
      before do
        allow(context.oauth_session).to receive_messages(configured?: true, pkce?: true)
        allow(context.oauth_session).to receive(:authorize_url).and_return('https://provider.test/authorize')
      end

      it 'sends a code challenge' do
        get '/oauth/connect'

        expect(context.oauth_session).to have_received(:authorize_url)
          .with(hash_including(code_challenge: an_instance_of(String)))
      end
    end

    context 'when oauth is not configured' do
      before { allow(context.oauth_session).to receive(:configured?).and_return(false) }

      it 'responds 400' do
        get '/oauth/connect'

        expect(last_response.status).to eq(400)
      end
    end
  end

  describe 'GET /oauth/callback' do
    before do
      allow(context.oauth_session).to receive_messages(configured?: true, pkce?: false, complete: nil)
      allow(context.oauth_session).to receive(:authorize_url) do |state:, **|
        @state = state
        'https://provider.test/authorize'
      end
    end

    it 'exchanges a valid code and redirects home' do
      get '/oauth/connect'
      get "/oauth/callback?code=abc&state=#{@state}"

      expect(last_response.headers['Location']).to eq('http://example.org/')
    end

    it 'passes the authorization code to the session' do
      get '/oauth/connect'
      get "/oauth/callback?code=abc&state=#{@state}"

      expect(context.oauth_session).to have_received(:complete).with(hash_including(code: 'abc'))
    end

    it 'rejects a mismatched state' do
      get '/oauth/callback?code=abc&state=forged'

      expect(last_response.status).to eq(400)
    end

    context 'when the provider sends no state back' do
      it 'completes the connection started last' do
        allow(context.oauth_session).to receive(:pkce?).and_return(true)
        allow(TRMNLP::OAuth::Pkce).to receive(:verifier).and_return('first', 'last')
        2.times { get '/oauth/connect' }
        get '/oauth/callback?code=abc&site_id=1'

        expect(context.oauth_session).to have_received(:complete).with(hash_including(code_verifier: 'last'))
      end

      it 'rejects a second callback' do
        get '/oauth/connect'
        2.times { get '/oauth/callback?code=abc' }

        expect(last_response.status).to eq(400)
      end

      it 'rejects a callback when no connection was started' do
        get '/oauth/callback?code=abc'

        expect(last_response.status).to eq(400)
      end
    end

    it 'rejects a wrong state while a connection is open' do
      get '/oauth/connect'
      get '/oauth/callback?code=abc&state=forged'

      expect(last_response.status).to eq(400)
    end

    it 'surfaces a provider error' do
      get '/oauth/callback?error=access_denied'

      expect(last_response.status).to eq(400)
    end

    it 'shows a provider error in plain text, so a script in the address does not run' do
      get '/oauth/callback', error: '<script>alert(1)</script>'

      expect(last_response.media_type).to eq('text/plain')
    end

    it 'shows a failed token exchange in plain text' do
      allow(context.oauth_session).to receive(:complete).and_raise(StandardError, '<script>alert(1)</script>')
      get '/oauth/connect'
      get '/oauth/callback?code=abc'

      expect(last_response.media_type).to eq('text/plain')
    end
  end

  describe 'GET /oauth/disconnect' do
    before { allow(context.oauth_session).to receive(:disconnect) }

    it 'clears the connection and redirects home' do
      get '/oauth/disconnect'

      expect(context.oauth_session).to have_received(:disconnect)
    end
  end

  describe 'GET /api/config' do
    it 'returns the plugin ID from settings.yml' do
      allow(context.config.plugin).to receive(:id).and_return(63_345)

      get '/api/config'

      expect(JSON.parse(last_response.body)['plugin_id']).to eq(63_345)
    end

    it 'says whether an OAuth account can be connected and is connected' do
      allow(context.oauth_session).to receive_messages(configured?: true, connected?: false)

      get '/api/config'

      expect(JSON.parse(last_response.body)['oauth']).to eq('configured' => true, 'connected' => false)
    end

    it 'says when live reload is off' do
      get '/api/config'

      expect(JSON.parse(last_response.body)['live_render']).to be(false)
    end

    it 'returns the custom field values from .trmnlp.yml' do
      get '/api/config'

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body['custom_fields']).to include('character_name' => 'Bluey')
    end

    it 'returns plugin field definitions, excluding author_bio' do
      definitions = [
        { 'keyname' => 'city', 'field_type' => 'string', 'name' => 'City' },
        { 'keyname' => 'bio', 'field_type' => 'author_bio', 'name' => 'Bio' }
      ]
      allow(context.config.plugin).to receive(:custom_field_definitions).and_return(definitions)

      get '/api/config'

      body = JSON.parse(last_response.body)
      expect(body['plugin_fields'].map { |f| f['keyname'] }).to eq(['city'])
    end
  end

  describe 'PATCH /api/config' do
    let(:tmp_root) { Dir.mktmpdir }
    let(:config_file) { File.join(tmp_root, '.trmnlp.yml') }
    let(:initial_config) do
      { 'time_zone' => 'America/New_York', 'custom_fields' => { 'character_name' => 'Bluey' } }
    end
    let(:context) do
      File.write(config_file, YAML.dump(initial_config))
      ctx = TRMNLP::Context.new(tmp_root)
      allow(ctx.poller).to receive(:poll_data)
      allow(ctx.config.project).to receive(:live_render?).and_return(false)
      ctx
    end

    after { FileUtils.remove_entry(tmp_root) }

    def patch_config(payload)
      patch '/api/config', payload, { 'CONTENT_TYPE' => 'application/json' }
    end

    it 'merges edits with the current file without stringifying unrelated values' do
      File.write(config_file, YAML.dump('custom_fields' => { 'limit' => 3 }))

      patch_config({ custom_fields: { counts: 'false' } }.to_json)

      expect(YAML.safe_load_file(config_file)['custom_fields']).to eq('limit' => 3, 'counts' => 'false')
    end

    it 'removes a field sent as null' do
      patch_config({ custom_fields: { character_name: nil } }.to_json)

      expect(YAML.safe_load_file(config_file)['custom_fields']).to eq({})
    end

    it 'saves the custom fields to .trmnlp.yml and reports them back stringified' do
      patch_config({ custom_fields: { character_name: 'Bingo', character_age: 6 } }.to_json)

      expect(last_response.status).to eq(200)
      body = JSON.parse(last_response.body)
      expect(body['success']).to be(true)
      expect(body['custom_fields']).to eq('character_name' => 'Bingo', 'character_age' => '6')
      expect(YAML.safe_load_file(config_file)['custom_fields']).to eq('character_name' => 'Bingo',
                                                                      'character_age' => 6)
    end

    context 'when another website sends the request' do
      before do
        patch '/api/config', { custom_fields: { character_name: 'Bingo' } }.to_json,
              { 'CONTENT_TYPE' => 'text/plain', 'HTTP_ORIGIN' => 'https://evil.test' }
      end

      it 'refuses it' do
        expect(last_response.status).to eq(403)
      end

      it 'leaves .trmnlp.yml as it was' do
        expect(YAML.safe_load_file(config_file)).to eq(initial_config)
      end
    end

    context 'when a script in the plugin page sends the request in Codespaces' do
      # serve sets this protection in Codespaces, whose proxy fails the stricter one.
      let(:app) { Class.new(described_class) { set :protection, true } }

      it 'refuses it' do
        patch '/api/config', { custom_fields: {} }.to_json, { 'CONTENT_TYPE' => 'text/plain', 'HTTP_ORIGIN' => 'null' }

        expect(last_response.status).to eq(403)
      end
    end

    it 'accepts a request from the preview page itself' do
      patch '/api/config', { custom_fields: {} }.to_json,
            { 'CONTENT_TYPE' => 'application/json', 'HTTP_ORIGIN' => 'http://example.org' }

      expect(last_response.status).to eq(200)
    end

    it 'keeps every field when two pages save at the same time' do
      allow(YAML).to receive(:dump).and_wrap_original do |dump, config|
        sleep 0.02
        dump.call(config)
      end
      %w[one two three].map do |name|
        Thread.new { Rack::MockRequest.new(app).patch('/api/config', input: { custom_fields: { name => 'x' } }.to_json) }
      end.each(&:join)
      expect(YAML.load_file(config_file)['custom_fields']).to include('one', 'two', 'three')
    end

    it 'preserves unrelated keys in .trmnlp.yml' do
      patch_config({ custom_fields: { character_name: 'Bingo' } }.to_json)

      expect(YAML.safe_load_file(config_file)['time_zone']).to eq('America/New_York')
    end

    context 'with a file the user wrote by hand' do
      let(:handwritten) do
        <<~YAML
          # my plugin
          time_zone: 'UTC' # for the tests

          custom_fields: # shown in the preview
            # the dog 🐶
            name:   "Bluey"   # or Bingo
            bio: | # two lines
              Six years old

              Lives in Brisbane

            # all the games
            games: # favorites
              - keepy uppy
              - "shadowlands"
            token: '{{ env.TOKEN }}'
            # age: 6

          # watched files
          watch: [src]
        YAML
      end

      before { context.paths.trmnlp_config.binwrite(handwritten) }

      def save_fields(fields)
        patch_config({ custom_fields: fields }.to_json)
        File.binread(config_file).force_encoding('UTF-8')
      end

      it 'changes only the value of a changed field' do
        expect(save_fields(name: 'Bingo # 2')).to eq(handwritten.sub('"Bluey"', "'Bingo # 2'"))
      end

      it 'adds a new field after the last one' do
        expect(save_fields(age: 6)).to eq(handwritten.sub("TOKEN }}'\n", "TOKEN }}'\n  age: 6\n"))
      end

      it 'removes only the lines of a removed field' do
        expect(save_fields(bio: nil)).to eq(handwritten.sub(/  bio:.*Brisbane\n/m, ''))
      end

      it 'keeps the comments beside a list it changes' do
        expect(save_fields(games: %w[chess go]))
          .to eq(handwritten.sub(/- keepy.*lands"/m, "- chess\n    - go"))
      end

      it 'keeps the comment beside text of several lines' do
        expect(save_fields(bio: "Seven\n\nyears"))
          .to eq(handwritten.sub('bio: |', 'bio: |-').sub(/Six.*Brisbane/m, "Seven\n\n    years"))
      end

      it 'keeps the comment beside a one-line value that becomes several lines' do
        expect(save_fields(name: "Bluey\nBingo"))
          .to eq(handwritten.sub(/name:.*/, "name:   |-   # or Bingo\n    Bluey\n    Bingo"))
      end

      it 'keeps the comments when it saves text that ends in empty lines' do
        expect(save_fields(bio: "Seven\n\n"))
          .to eq(handwritten.sub('bio: |', 'bio: "Seven\\n\\n"').sub(/\n    Six.*Brisbane/m, ''))
      end

      it 'keeps a long value on one line' do
        expect(save_fields(name: 'dog ' * 50)).to include("name:   '#{'dog ' * 50}'   # or Bingo")
      end

      it 'keeps the comments when it removes the last field' do
        expect(save_fields(name: nil, bio: nil, games: nil, token: nil)).to eq(<<~YAML)
          # my plugin
          time_zone: 'UTC' # for the tests

          custom_fields: {} # shown in the preview
            # the dog 🐶

            # all the games
            # age: 6

          # watched files
          watch: [src]
        YAML
      end

      it 'does not write the file when no value changes' do
        expect(save_fields(name: 'Bluey')).to eq(handwritten)
      end

      it 'keeps Windows line endings' do
        windows = handwritten.gsub("\n", "\r\n")
        context.paths.trmnlp_config.binwrite(windows)

        expect(save_fields(age: 6)).to eq(windows.sub("TOKEN }}'\r\n", "TOKEN }}'\r\n  age: 6\r\n"))
      end
    end

    {
      'without custom_fields' => ["# mine\nwatch: [src]", "# mine\nwatch: [src]\ncustom_fields:\n  age: 6\n"],
      'with only a comment' => ["# mine\n", "# mine\ncustom_fields:\n  age: 6\n"],
      'with only ---' => ["---\n", "---\ncustom_fields:\n  age: 6\n"],
      'with an empty custom_fields' => ["custom_fields: # mine\nwatch: [src]\n",
                                        "custom_fields: # mine\n  age: 6\nwatch: [src]\n"],
      'with custom_fields on one line' => ["custom_fields: {name: Bluey} # mine\n",
                                           "custom_fields: # mine\n  name: Bluey\n  age: 6\n"],
      'with a commented-out item in its last list' => [
        "custom_fields:\n  games:\n    - chess\n    # - go\n  # end\n",
        "custom_fields:\n  games:\n    - chess\n    # - go\n  age: 6\n  # end\n"
      ],
      'with empty lines kept at the end of its last field' => [
        "# mine\ncustom_fields:\n  bio: |+\n    Six\n\nwatch: [src]\n",
        "# mine\ncustom_fields:\n  bio: |+\n    Six\n\n  age: 6\nwatch: [src]\n"
      ],
      'with a line end that only YAML counts' => ["# mine\u2028custom_fields: {}\n", "---\ncustom_fields:\n  age: 6\n"],
      'in a shape that cannot be edited in place' => ["{custom_fields: {name: Bluey}} # mine\n",
                                                      "---\ncustom_fields:\n  name: Bluey\n  age: 6\n"]
    }.each do |shape, (before, after)|
      it "saves a field to a file #{shape}" do
        context.paths.trmnlp_config.write(before)
        patch_config({ custom_fields: { age: 6 } }.to_json)

        expect(File.read(config_file)).to eq(after)
      end
    end

    it 'keeps the comments of a new plugin when it saves text that ends in empty lines' do
      template = File.read(File.join(__dir__, '../../../templates/init/.trmnlp.yml'))
      context.paths.trmnlp_config.write(template)
      patch_config({ custom_fields: { bio: "Six\nSeven\n\n" } }.to_json)

      expect(File.read(config_file))
        .to eq(template.sub('custom_fields: {}', "custom_fields:\n  bio: \"Six\\nSeven\\n\\n\""))
    end

    it 'keeps the comments when an item of a list ends in empty lines' do
      context.paths.trmnlp_config.write("# mine\ncustom_fields:\n  bio: Six\n")
      patch_config({ custom_fields: { bio: ["Six\nSeven\n\n"] } }.to_json)

      expect(File.read(config_file)).to eq("# mine\ncustom_fields:\n  bio: [\"Six\\nSeven\\n\\n\"]\n")
    end

    it 'keeps the comments of a file without a newline at its end' do
      context.paths.trmnlp_config.write("# mine\ncustom_fields:\n  age: 6")
      patch_config({ custom_fields: { bio: "Six\nSeven\n" } }.to_json)

      expect(File.read(config_file)).to eq("# mine\ncustom_fields:\n  age: 6\n  bio: |\n    Six\n    Seven\n")
    end

    it 'keeps the comments when text that starts with empty lines replaces a list' do
      context.paths.trmnlp_config.write("# mine\ncustom_fields:\n  bio:\n    - Six\n  age: 6\n")
      patch_config({ custom_fields: { bio: "\n\nSix" } }.to_json)

      expect(File.read(config_file)).to start_with("# mine\n")
    end

    it 'leaves a file that is not valid YAML as it was' do
      context.paths.trmnlp_config.write("custom_fields: [\n")
      patch_config({ custom_fields: { age: 6 } }.to_json)

      expect([last_response.status, File.read(config_file)]).to eq([500, "custom_fields: [\n"])
    end

    it 're-polls so the new values reach polling URLs and headers' do
      patch_config({ custom_fields: {} }.to_json)

      expect(context.poller).to have_received(:poll_data).at_least(:twice)
    end

    it 'rejects a body that is not valid JSON' do
      patch_config('{nope')

      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)['error']).to include('not valid JSON')
    end

    it 'rejects a body that is not a JSON object' do
      patch_config('[1, 2, 3]')

      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)['error']).to include('must be a JSON object')
    end

    it 'rejects custom_fields that is not a JSON object' do
      patch_config({ custom_fields: 'nope' }.to_json)

      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)['error']).to include('custom_fields must be a JSON object')
    end

    it 'rejects blank field names' do
      patch_config({ custom_fields: { '  ' => 'value' } }.to_json)

      expect(last_response.status).to eq(400)
      expect(JSON.parse(last_response.body)['error']).to include('cannot be blank')
    end

    it 'leaves .trmnlp.yml untouched when validation fails' do
      patch_config({ custom_fields: 'nope' }.to_json)

      expect(YAML.safe_load_file(config_file)).to eq(initial_config)
    end

    it 'reports unexpected failures as a 500 error' do
      allow(context.config.project).to receive(:reload!).and_raise(TRMNLP::InvalidConfig, 'boom')

      patch_config({ custom_fields: {} }.to_json)

      expect(last_response.status).to eq(500)
      expect(JSON.parse(last_response.body)['error']).to eq('boom')
    end
  end

  describe 'POST /webhook' do
    let(:payload) { '{"merge_variables":{"items":[1,2,3]}}' }

    before do
      allow(context.webhook_receiver).to receive(:call)
        .with(payload, { 'merge_strategy' => 'stream' })
        .and_return([422, { message: 'nope' }])
      post '/webhook?merge_strategy=stream', payload, { 'CONTENT_TYPE' => 'application/json' }
    end

    it 'answers with the status from the receiver' do
      expect(last_response.status).to eq(422)
    end

    it 'answers with the JSON body from the receiver' do
      expect(JSON.parse(last_response.body)).to eq('message' => 'nope')
    end
  end

  describe 'POST /callback' do
    let(:payload) { '{"merge_variables":{"items":[1]}}' }

    before do
      allow(context.async_callback).to receive(:call).with(payload, '3').and_return([410, { message: 'gone' }])
      post '/callback?v=3', payload, { 'CONTENT_TYPE' => 'application/json' }
    end

    it 'answers with the status from the callback' do
      expect(last_response.status).to eq(410)
    end

    it 'answers with the JSON body from the callback' do
      expect(JSON.parse(last_response.body)).to eq('message' => 'gone')
    end
  end
end
