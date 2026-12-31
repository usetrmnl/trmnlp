# frozen_string_literal: true

require 'spec_helper'
require 'json'
require 'open3'
require 'tmpdir'

# Runs `trmnlp test` for real: RSpec, the pipeline, Firefox and the matchers, on a plugin with its own tests.
RSpec.describe 'trmnlp test' do
  let(:plugin_dir) { Dir.mktmpdir('trmnlp-test-command-') }
  let(:trmnlp) { File.expand_path('../../../../bin/trmnlp', __dir__) }
  let(:spec_body) do
    <<~RUBY
      device = { width: 800, height: 480, bit_depth: 1, screen_classes: 'screen screen--1bit screen--og_png screen--md' }

      RSpec.describe 'Greeting' do
        it 'transforms the mocked answer' do
          expect(trmnl.transform(device:, mocks: { 'https://api.test/*' => { json: { name: 'Ada' } } }).data)
            .to include('greeting' => 'Hello Ada')
        end

        it 'shows it on the screen' do
          screen = trmnl.render(device:, mocks: { 'https://api.test/*' => { json: { name: 'Ada' } } })
          expect(screen).to have_css('.title', text: 'Hello Ada').and have_no_overflow
          expect(screen).to match_snapshot
        end

        it 'reports no problems on a clean page' do
          expect(trmnl.render(device:, data: { name: 'Ada' }, transform: false)).to have_no_problems
        end

        it 'reports what went wrong on the page' do
          broken = '<script>throw new Error("boom")</script><img src="https://missing.invalid/a.png">'
          problems = trmnl.render(device:, data: { name: 'Ada' }, transform: false, head: broken).problems
          expect(problems).to include(a_string_including('boom'), a_string_including('failed to load https://missing.invalid'))
        end

        it 'ignores the notice Firefox raises when a ResizeObserver resizes what it observes' do
          growing = '<script>addEventListener("DOMContentLoaded", () => { const title = document.querySelector(".title"); ' \
                    'title.style.display = "block"; new ResizeObserver(() => { title.style.height = ' \
                    '`${title.offsetHeight + 1}px`; }).observe(title); });</script>'
          expect(trmnl.render(device:, data: { name: 'Ada' }, transform: false, head: growing)).to have_no_problems
        end

        it 'renders in a fresh browser when asked' do
          screen = trmnl.render(device:, data: { name: 'Ada' }, transform: false, fresh_browser: true)
          expect(screen.evaluate('document.querySelector(".title") !== null')).to be(true)
        end

        it 'renders narrower than a Firefox window can be, as an OG in portrait' do
          screen = trmnl.render(device: { width: 480, height: 800 }, data: { name: 'Ada' }, transform: false)
          expect(screen.evaluate('[innerWidth, innerHeight]')).to eq([480, 800])
        end

        it 'tests another plugin folder' do
          expect(trmnl.plugin(Dir.pwd).transform(device:, data: { name: 'Bo' }).data).to include('greeting' => 'Hello Bo')
        end

        it "stops the page's timers once it is drawn" do
          head = '<script>window.ticks = 0; setInterval(() => window.ticks++, 20); ' \
                 'setTimeout(() => window.late = true, 6000);</script>'
          screen = trmnl.render(device:, data: { name: 'Ada' }, transform: false, head:)
          ticks = screen.evaluate('window.ticks')
          sleep 0.3
          expect(screen.evaluate('[window.ticks, window.late === undefined]')).to eq([ticks, true])
        end

        it "stops the page's timers when the page wraps setTimeout" do
          head = '<script>window.ticks = 0; setInterval(() => window.ticks++, 20); ' \
                 'const native = setTimeout; window.setTimeout = (f, ms) => ({ id: native(f, ms) });</script>'
          screen = trmnl.render(device:, data: { name: 'Ada' }, transform: false, head:)
          ticks = screen.evaluate('window.ticks')
          sleep 0.3
          expect(screen.evaluate('window.ticks')).to eq(ticks)
        end

        it 'waits for a page that finishes drawing late' do
          screen = trmnl.render(device:, data: { name: 'Ada' }, transform: false,
                                head: '<script>window.drawLater = () => setTimeout(() => window.drawn = true, 300);</script>',
                                wait_for: 'window.drawLater && (window.drawStarted ||= (window.drawLater(), true)) && window.drawn')
          expect(screen.evaluate('window.drawn')).to be(true)
        end
      end
    RUBY
  end

  before do
    src = File.join(plugin_dir, 'src')
    FileUtils.mkdir_p([src, File.join(plugin_dir, 'tests')])
    File.write(File.join(plugin_dir, '.trmnlp.yml'), '{}')
    write_settings("name: Greeting\nstrategy: polling\npolling_url: https://api.test/person\n")
    File.write(File.join(src, 'transform.rb'), "def run(input) = { 'greeting' => \"Hello \#{input['name']}\" }")
    File.write(File.join(src, 'full.liquid'), '<div class="layout"><span class="title">{{ greeting }}</span></div>')
    File.write(File.join(plugin_dir, 'tests', 'greeting_spec.rb'), spec_body)
  end

  after { FileUtils.remove_entry(plugin_dir) }

  # Pinned to the bundled release: the run reads the published manifest, whose latest trmnl.com may not serve yet.
  def write_settings(yaml)
    pinned = "framework_version: '#{TRMNLP::FrameworkVersion.latest}'\n"
    File.write(File.join(plugin_dir, 'src', 'settings.yml'), pinned + yaml)
  end

  def run_tests(*options)
    Open3.capture2e({ 'CI' => nil }, RbConfig.ruby, trmnlp, 'test', '--dir', plugin_dir, *options)
  end

  it 'passes a plugin whose tests hold, and exits cleanly' do
    expect(run_tests).to match([include('11 examples, 0 failures'), be_success])
  end

  context 'with --report' do
    let(:report_dir) { File.join(plugin_dir, 'report') }
    let(:report) { JSON.parse(File.read(File.join(report_dir, 'report.json'))) }

    before { run_tests('--report', report_dir) }

    it 'writes the page, and keeps each screen it rendered with the boxes it drew' do
      screen = report['examples'].flat_map { it['screens'] }.first

      expect([File.read(File.join(report_dir, 'index.html')), File.exist?(File.join(report_dir, screen['image'])),
              screen['outlines']])
        .to match([include('shows it on the screen'), true, include(include('tag' => 'span'))])
    end
  end

  context 'with asset overrides' do
    let(:asset_url) { 'https://assets.example.test/theme.js' }
    let(:spec_body) do
      <<~'RUBY'
        RSpec.describe 'Overrides' do
          let(:url) { 'https://assets.example.test/theme.js' }
          let(:head) { %(<script src="#{url}"></script>) }

          it 'lets a test override the project with inline JavaScript' do
            screen = trmnl.render(data: {}, transform: false, head:,
                                  asset_overrides: { url => { body: 'window.assetSource = "test"',
                                                               content_type: 'text/javascript' } })
            expect(screen.evaluate('window.assetSource')).to eq('test')
          end

          it 'uses the project override in the next example' do
            screen = trmnl.render(data: {}, transform: false, head:)
            expect(screen.evaluate('window.assetSource')).to eq('project')
          end

          it 'accepts overrides on a transform too' do
            expect { trmnl.transform(data: {}, transform: false, asset_overrides: { url => { body: 'x' } }) }
              .not_to raise_error
          end
        end
      RUBY
    end

    before do
      File.write(File.join(plugin_dir, 'theme.js'), 'window.assetSource = "project"')
      File.write(File.join(plugin_dir, '.trmnlp.yml'), { 'asset_overrides' => { asset_url => 'theme.js' } }.to_yaml)
    end

    it 'serves test and project overrides without leaking across examples' do
      expect(run_tests).to match([include('3 examples, 0 failures'), be_success])
    end

    it 'lists substitutions in the report' do
      report_dir = File.join(plugin_dir, 'report')
      run_tests('--report', report_dir)
      report = JSON.parse(File.read(File.join(report_dir, 'report.json')))
      swaps = report['examples'].flat_map { it['screens'] }.flat_map { it['asset_swaps'] }
      expect(swaps).to include(hash_including('url' => asset_url, 'kind' => 'override'))
    end
  end

  context 'with pages opened from the page server' do
    let(:spec_body) do
      <<~'RUBY'
        device = { width: 800, height: 480, bit_depth: 1, screen_classes: 'screen screen--1bit screen--og_png screen--md' }

        RSpec.describe 'Greeting' do
          let(:screen) { trmnl.render(device:, data: { name: 'Ada' }, transform: false) }

          it 'opens the page from a local address, where its scripts find the stylesheets applied' do
            head = '<script>window.seen = getComputedStyle(document.documentElement).getPropertyValue("--black");</script>'
            screen = trmnl.render(device:, data: { name: 'Ada' }, transform: false, head:)
            expect(screen.evaluate('[location.origin, window.seen]'))
              .to match([start_with('http://127.0.0.1:'), a_string_matching(/\S/)])
          end

          it 'draws what the page draws written into a blank one, as TRMNL writes it' do
            pool = TRMNLP::BrowserPool.new(driver_factory: TRMNLP::FirefoxDriver.method(:build), max_size: 1)
            blank = TRMNLP::ScreenGenerator.new(screen.html, screenshot: TRMNLP::Screenshot.new(pool:),
                                                             width: 800, height: 480, color_depth: 1).process
            snapshot = TRMNLP::Testing::Snapshot.new(screen, name: 'blank', dir: Dir.mktmpdir)
            FileUtils.mkdir_p(File.dirname(snapshot.path))
            FileUtils.cp(blank.path, snapshot.path)
            expect(snapshot.mismatch).to be_nil
          ensure
            pool&.shutdown
          end

          it 'gives the page no storage or cookies, as about:blank has none' do
            storage = '(() => { try { return localStorage.length; } catch (error) { return error.name; } })()'
            expect(screen.evaluate("[#{storage}, (document.cookie = 'a=1', document.cookie)]")).to eq(['SecurityError', ''])
          end

          it 'sends no Referer, as about:blank sends none' do
            server = TCPServer.new('127.0.0.1', 0)
            request = Thread.new do
              socket = server.accept
              lines = []
              while (line = socket.gets) && line != "\r\n" do lines << line end
              socket.write("HTTP/1.1 404 Not Found\r\ncontent-length: 0\r\n\r\n")
              socket.close
              lines
            end
            trmnl.render(device:, data: { name: 'Ada' }, transform: false,
                         head: "<img src='http://127.0.0.1:#{server.addr[1]}/a.png'>")
            expect(request.value.grep(/\A(GET|referer)/i)).to eq(["GET /a.png HTTP/1.1\r\n"])
          end
        end
      RUBY
    end

    it 'gives each page what TRMNL gives a page written into about:blank, and draws it the same' do
      expect(run_tests.first).to include('4 examples, 0 failures')
    end
  end

  context "with the publishable recipe's examples" do
    let(:greeting_markup) { '<div class="layout"><span class="title">{{ greeting }}</span></div>' }
    let(:quadrant) { greeting_markup }
    let(:spec_body) do
      <<~RUBY
        RSpec.describe 'Greeting' do
          let(:mocks) { { 'https://api.test/*' => { json: { name: 'Ada' } } } }

          it_behaves_like 'a publishable recipe', screens: [{ device: { model: 'og_test', width: 800, height: 480 } }]
        end
      RUBY
    end

    before do
      %w[half_horizontal half_vertical].each do |view|
        File.write(File.join(plugin_dir, 'src', "#{view}.liquid"), greeting_markup)
      end
      File.write(File.join(plugin_dir, 'src', 'quadrant.liquid'), quadrant)
    end

    it 'draws every view, runs the transform, and draws when the API fails' do
      expect(run_tests.first).to include('14 examples, 0 failures')
    end

    context 'when the plugin asks for a url its mocks do not answer' do
      before do
        write_settings("name: Greeting\nstrategy: polling\npolling_url: https://other.test/person?key=secret\n")
      end

      it 'names the url without its query, once' do
        expect(run_tests.first).to include('has a mock for every request it makes')
          .and include('GET https://other.test/person').and(satisfy { !it.include?('key=secret') })
      end
    end

    context 'when it compares a view with its dark mode' do
      let(:spec_body) do
        <<~RUBY
          page_loads = 0
          TRMNLP::Screenshot.prepend(Module.new { define_method(:show) { |*args, **options| page_loads += 1; super(*args, **options) } })

          RSpec.describe 'Greeting' do
            after(:context) { puts "page loads: \#{page_loads}" }

            it_behaves_like 'a publishable recipe', screens: [{ device: { model: 'og_test', width: 800, height: 480 } }]
          end
        RUBY
      end

      # The fifth example of the group is the first dark mode check, after one for each of the four views.
      it 'loads each of the two pages once' do
        expect(run_tests('tests/greeting_spec.rb[1:1:5]').first).to include('1 example, 0 failures', "page loads: 2\n")
      end
    end

    context 'when a view draws its text in a fixed black' do
      let(:quadrant) { '<div class="layout"><span class="title" style="color:#000">{{ greeting }}</span></div>' }

      it 'names the view that loses its content in dark mode' do
        expect(run_tests.first).to include("keeps the quadrant view's content in dark mode")
          .and include('stay black on the black screen')
      end
    end

    context 'when one icon is drawn in a fixed black' do
      let(:quadrant) do
        '<div class="layout layout--col"><span class="title">{{ greeting }}, {{ greeting }}, {{ greeting }}</span>' \
          '<svg class="icon" width="40" height="40"><circle cx="20" cy="20" r="15" stroke="black" stroke-width="4" ' \
          'fill="none"/></svg></div>'
      end

      it 'names the icon that turns black on black' do
        expect(run_tests.first).to include("keeps the quadrant view's content in dark mode")
          .and include('svg.icon')
      end
    end

    context 'when an icon follows dark mode' do
      let(:quadrant) do
        '<div class="layout layout--col"><span class="title">{{ greeting }}</span>' \
          '<svg width="40" height="40"><circle cx="20" cy="20" r="15" stroke="currentColor" stroke-width="4" ' \
          'fill="none"/></svg></div>'
      end

      it 'keeps it' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context "when the Framework's adaptive icon fails to load in dark mode" do
      let(:quadrant) do
        <<~HTML
          <div class="layout layout--col"><span class="title">{{ greeting }}, {{ greeting }}, {{ greeting }}</span>
          <img id="icon" class="image--adaptive" data-adaptive width="40" height="40"></div>
          <script>
            const svg = "data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' width='40' height='40'%3E" +
              "%3Ccircle cx='20' cy='20' r='15' stroke='black' stroke-width='5' fill='none'/%3E%3C/svg%3E";
            const dark = document.querySelector('.screen--dark-mode');
            icon.src = svg;
            icon.style.setProperty('--framework-icon-src', dark ? 'url("http://127.0.0.1:1/icon.svg")' : `url("${svg}")`);
          </script>
        HTML
      end

      it 'leaves it out, since its color follows dark mode' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context 'when a view has no markup' do
      before { FileUtils.rm(File.join(plugin_dir, 'src', 'quadrant.liquid')) }

      it 'fails the view, which draws only the error' do
        expect(run_tests.first).to include('draws the quadrant view on og_test without page errors')
      end
    end

    context 'when text runs under the title bar' do
      let(:quadrant) do
        rows = (1..12).map { |row| %(<span class="title">Row #{row}</span>) }.join
        title_bar = '<div class="title_bar"><span class="title">Rows</span></div>'
        %(<div class="layout layout--col layout--top">#{rows}</div>#{title_bar})
      end

      it 'names the text the title bar cuts' do
        expect(run_tests.first).to include('draws the quadrant view on og_test without page errors')
          .and include('"Row 12" past the title bar')
      end
    end

    context "when a box that hides its overflow ends inside the last letter's spacing" do
      let(:quadrant) do
        spaced = 'display: inline-block; letter-spacing: 24px; margin-right: -12px'
        '<div class="layout"><div style="display: inline-block; overflow: hidden">' \
          "<span class=\"title\" style=\"#{spaced}\">Ada</span></div></div>"
      end

      it 'passes the text, whose letters all show' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context 'when the cut text has an emoji where its name is shortened' do
      let(:quadrant) do
        rows = Array.new(12) { %(<span class="title">#{'a' * 39}\u{1F600}</span>) }.join
        title_bar = '<div class="title_bar"><span class="title">Rows</span></div>'
        %(<div class="layout layout--col layout--top">#{rows}</div>#{title_bar})
      end

      it 'names the text the title bar cuts' do
        expect(run_tests.first).to include('past the title bar')
      end
    end

    context 'when the title bar is hidden' do
      let(:quadrant) do
        %(#{greeting_markup}<div class="title_bar" style="display: none"><span class="title">Rows</span></div>)
      end

      it 'passes the text' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context 'when the title bar sits above the layout' do
      let(:quadrant) { %(<div class="title_bar"><span class="title">Rows</span></div>#{greeting_markup}) }

      it 'passes the text below it' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context 'when a view draws nothing' do
      let(:quadrant) { '<div class="layout"><span class="title">{{ missing }}</span></div>' }

      it 'names the blank view' do
        expect(run_tests.first).to include('draws the quadrant view on og_test without page errors')
          .and include('draws nothing in its layout')
      end
    end

    context 'when a view shows a leaked value' do
      let(:quadrant) { greeting_markup.sub('{{ greeting }}', '{{ greeting }} undefined') }

      it 'names the view and the screen' do
        expect(run_tests.first).to include('draws the quadrant view on og_test without page errors')
      end
    end

    context 'with a select field' do
      before do
        write_settings(<<~YAML)
          name: Greeting
          strategy: polling
          polling_url: https://api.test/person
          custom_fields:
            - keyname: mood
              field_type: select
              options: [Calm, { Very loud: loud }]
              default: calm
        YAML
        loud_leaks = "{% if trmnl.plugin_settings.custom_fields_values.mood == 'loud' %} NaN{% endif %}"
        File.write(File.join(plugin_dir, 'src', 'full.liquid'), greeting_markup.sub('</span>', "#{loud_leaks}</span>"))
      end

      it 'draws the full view with each option, and names the one that breaks' do
        expect(run_tests.first)
          .to include('draws the full view on og_test with mood set to loud').and include('16 examples, 1 failure')
      end
    end

    context 'with a select option the transform cannot draw' do
      before do
        write_settings(<<~YAML)
          name: Greeting
          strategy: polling
          polling_url: https://{{ mood }}.test/person
          custom_fields:
            - keyname: mood
              field_type: select
              options: [Calm, Loud, Huge, Away]
              default: calm
        YAML
        File.write(File.join(plugin_dir, 'src', 'transform.rb'), <<~RUBY)
          def run(input)
            mood = input.dig('trmnl', 'plugin_settings', 'custom_fields_values', 'mood')
            raise 'no greeting for loud' if mood == 'loud'

            { 'greeting' => mood == 'huge' ? 'Ada' * 40_000 : 'Ada' }
          end
        RUBY
      end

      let(:spec_body) do
        <<~RUBY
          RSpec.describe 'Greeting' do
            let(:mocks) { %w[calm loud huge].to_h { ["https://\#{it}.test/*", { json: { name: 'Ada' } }] } }

            it_behaves_like 'a publishable recipe', screens: [{ device: { model: 'og_test', width: 800, height: 480 } }]
          end
        RUBY
      end

      # One run for the three examples, since it fails each of the three options.
      output = nil
      before { output ||= run_tests.first }

      it 'fails the option whose request no mock answers' do
        expect(output).to include('expected a mock for every request, but none answers: GET https://away.test')
      end

      it 'fails the option whose transform raises' do
        expect(output).to include('expected the transform to run without error, but: ')
          .and include('no greeting for loud')
      end

      it 'fails the option whose data is past the payload limit' do
        expect(output).to include('with mood set to huge').and include('Large payload received')
      end
    end

    context 'with a boolean field' do
      before do
        write_settings(<<~YAML)
          name: Greeting
          strategy: polling
          polling_url: https://api.test/person
          custom_fields:
            - keyname: shout
              field_type: boolean
        YAML
        shout_leaks = "{% if trmnl.plugin_settings.custom_fields_values.shout == 'false' %} NaN{% endif %}"
        File.write(File.join(plugin_dir, 'src', 'full.liquid'), greeting_markup.sub('</span>', "#{shout_leaks}</span>"))
      end

      it 'draws the full view switched on and off, and names the one that breaks' do
        expect(run_tests.first)
          .to include('draws the full view on og_test with shout set to false').and include('16 examples, 1 failure')
      end
    end

    context 'with option screens' do
      let(:spec_body) do
        <<~RUBY
          RSpec.describe 'Greeting' do
            let(:mocks) { { 'https://api.test/*' => { json: { name: 'Ada' } } } }

            it_behaves_like 'a publishable recipe', screens: [{ device: { model: 'og_test', width: 800, height: 480 } }],
                                                    option_screens: [{ device: { model: 'og_test', width: 800, height: 480 } },
                                                                     { device: { model: 'x_test', width: 1872, height: 1404 } }]
          end
        RUBY
      end

      before do
        write_settings(<<~YAML)
          name: Greeting
          strategy: polling
          polling_url: https://api.test/person
          custom_fields:
            - keyname: shout
              field_type: boolean
        YAML
      end

      it 'draws each option on each of them' do
        expect(run_tests.first).to include('18 examples, 0 failures')
      end
    end

    context 'with a screen in dark mode' do
      let(:spec_body) do
        <<~RUBY
          RSpec.describe 'Greeting' do
            let(:mocks) { { 'https://api.test/*' => { json: { name: 'Ada' } } } }

            it_behaves_like 'a publishable recipe',
                            screens: [{ device: { model: 'og_test', width: 800, height: 480 }, dark_mode: true }]
          end
        RUBY
      end

      let(:report_dir) { File.join(plugin_dir, 'report') }

      it 'names the dark mode in the example' do
        run_tests('--report', report_dir)
        report = JSON.parse(File.read(File.join(report_dir, 'report.json')))
        descriptions = report['examples'].map { it['description'] }

        expect(descriptions)
          .to include(a_string_including('draws the full view on og_test dark mode without page errors'))
      end
    end

    context "with the group's data for a webhook plugin" do
      let(:spec_body) do
        <<~RUBY
          RSpec.describe 'Greeting' do
            let(:data) { { greeting: 'Ada' } }

            it_behaves_like 'a publishable recipe', screens: [{ device: { model: 'og_test', width: 800, height: 480 } }]
          end
        RUBY
      end

      before do
        write_settings("name: Greeting\nstrategy: webhook\n")
        markup = greeting_markup.sub('</span>', "{% if greeting != 'Ada' %} undefined{% endif %}</span>")
        %w[full half_horizontal half_vertical quadrant].each do |view|
          File.write(File.join(plugin_dir, 'src', "#{view}.liquid"), markup)
        end
      end

      it 'renders every view with it' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context "with the group's variables and now" do
      let(:spec_body) do
        <<~RUBY
          RSpec.describe 'Greeting' do
            let(:mocks) { { 'https://api.test/*' => { json: { name: 'Ada' } } } }
            let(:variables) { { city: 'Lisbon' } }
            let(:now) { '2030-01-02T08:00:00Z' }

            it_behaves_like 'a publishable recipe', screens: [{ device: { model: 'og_test', width: 800, height: 480 } }]
          end
        RUBY
      end

      before do
        File.write(File.join(plugin_dir, 'src', 'transform.rb'), "def run(input) = { 'city' => input['city'] }")
        missing = "{% if city != 'Lisbon' or trmnl.system.timestamp_utc != 1893571200 %} undefined{% endif %}"
        markup = greeting_markup.sub('{{ greeting }}', '{{ city }}').sub('</span>', "#{missing}</span>")
        %w[full half_horizontal half_vertical quadrant].each do |view|
          File.write(File.join(plugin_dir, 'src', "#{view}.liquid"), markup)
        end
      end

      it 'renders with them' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context 'when a view cuts its text short on purpose' do
      let(:quadrant) do
        style = 'display: block; white-space: nowrap; overflow: hidden; text-overflow: ellipsis'
        greeting_markup.sub('{{ greeting }}', 'Ada ' * 200).sub('">', %(" style="#{style}">))
      end

      it 'leaves the ellipsis to the recipe' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context 'when the Framework clamped text that fits the width its parent gives it' do
      let(:quadrant) do
        '<div class="layout"><div class="w--full"><span class="label" ' \
          'data-clamp-original="{{ greeting }} Lovelace">{{ greeting }}...</span></div></div>'
      end

      it 'names the text it cut' do
        expect(run_tests.first)
          .to include('cut short with room to spare').and include('(all of "Hello Ada Lovelace" fits)')
      end
    end

    context 'when the Framework clamped text too long for its line' do
      let(:long_text) { 'Ada ' * 200 }
      let(:quadrant) do
        %(<div class="layout"><div class="w--full">
          <span class="label" data-clamp-original="#{long_text}">Ada...</span></div></div>)
      end

      it 'passes' do
        expect(run_tests.first).to include('14 examples, 0 failures')
      end
    end

    context 'when a view draws text over other text' do
      let(:quadrant) do
        '<div class="layout"><div style="position: relative"><span class="title">{{ greeting }}</span>' \
          '<span class="title" style="position: absolute; left: 0; top: 0">Over it</span></div></div>'
      end

      it 'names both texts' do
        expect(run_tests.first).to include('draws "Hello Ada" and "Over it" over each other')
      end
    end

    context 'when text drawn over other text has an emoji where its name is shortened' do
      let(:quadrant) do
        '<div class="layout"><div style="position: relative"><span class="title">{{ greeting }}</span>' \
          "<span class=\"title\" style=\"position: absolute; left: 0; top: 0\">#{'a' * 39}\u{1F600}</span></div></div>"
      end

      it 'names both texts' do
        expect(run_tests.first).to include('over each other')
      end
    end
  end

  context 'with a QR code on the screen' do
    let(:spec_body) do
      <<~RUBY
        RSpec.describe 'Greeting' do
          it 'scans the code' do
            screen = trmnl.render(device: { width: 800, height: 480 }, data: { name: 'Ada' })
            expect(screen).to have_qr_code.and have_qr_code('Hello Ada', within: '#code')
            expect(screen).to have_qr_code(/Ada/)
            expect(screen).not_to have_qr_code(within: '.title')
            expect(screen).to have_qr_code('Hello Bo')
          end
        end
      RUBY
    end

    before do
      File.write(File.join(plugin_dir, 'src', 'full.liquid'),
                 '<div class="layout"><div id="code">{{ greeting | qr_code }}</div><span class="title">Hi</span></div>')
    end

    it 'reads its text, and names what it read when another was expected' do
      expect(run_tests.first).to include('expected a QR code reading "Hello Bo"', 'but found "Hello Ada"')
    end
  end

  context 'with now: on a render' do
    let(:spec_body) do
      <<~RUBY
        device = { width: 800, height: 480 }
        now = '2030-01-02T03:04:05Z'
        page_scripts = "<script>window.clockLag = Date.now() - \#{Time.iso8601(now).to_i * 1000} - performance.now();</script>" \\
                       '<script>window.calledWithoutNew = Date();</script>' \\
                       '<script>window.formattedYear = new Intl.DateTimeFormat("en", { year: "numeric" }).format();</script>'

        RSpec.describe 'Page clock' do
          let(:screen) { trmnl.render(device:, data: { name: 'Ada' }, transform: false, now:, head: page_scripts) }

          # A fresh browser boots between building the page and loading it, which a clock set in Ruby would lose.
          it 'starts at now: when the page loads, not when the test builds it' do
            screen = trmnl.render(device:, data: { name: 'Ada' }, transform: false, now:, head: page_scripts, fresh_browser: true)
            expect(screen.evaluate('window.clockLag')).to be_within(250).of(0)
          end

          it 'answers Date() called without new' do
            expect(screen.evaluate('window.calledWithoutNew')).to include('2030')
          end

          it 'formats a date given no argument at now:' do
            expect(screen.evaluate('window.formattedYear')).to eq('2030')
          end
        end
      RUBY
    end

    it 'gives page scripts a clock that starts at now:' do
      expect(run_tests.first).to include('3 examples, 0 failures')
    end
  end

  context 'on a device the Framework scales' do
    let(:spec_body) do
      <<~'RUBY'
        device = { width: 1872, height: 1404, bit_depth: 4, screen_classes: 'screen screen--4bit screen--v2 screen--lg' }
        unscaled = '<style>.trmnl .screen { --pixel-ratio: 1 !important; }</style>'
        rows = (1..20).map { "<tr><td><span class='label'>Row #{it}</span></td></tr>" }.join
        table = %(<div class="layout"><table class="table" data-table-limit="true"><tbody>#{rows}</tbody></table></div>)
        clamp = %(<div class="layout"><div style="width: 200px"><span class="description" data-clamp="2">#{'word ' * 60}</span></div></div>)
        shown = '[...document.querySelectorAll(".view")].map((view) => view.innerText).join()'

        RSpec.describe 'Scaling' do
          def shown_on(device, markup, head: nil) = trmnl.render(device:, data: { markup: }, transform: false, head:)

          it 'limits a table to the rows the device shows' do
            expect(shown_on(device, table).evaluate(shown)).to eq(shown_on(device, table, head: unscaled).evaluate(shown))
          end

          it 'clamps text to the lines the device shows' do
            expect(shown_on(device, clamp).evaluate(shown)).to eq(shown_on(device, clamp, head: unscaled).evaluate(shown))
          end

          it 'draws the screen at the size of the device' do
            expect(shown_on(device, table).evaluate('document.querySelector(".screen").getBoundingClientRect().width'))
              .to eq(1872)
          end
        end
      RUBY
    end

    before do
      File.write(File.join(plugin_dir, 'src', 'full.liquid'), '{{ markup }}')
    end

    it 'lays the page out at its CSS size while its scripts run' do
      expect(run_tests.first).to include('3 examples, 0 failures')
    end
  end

  context 'with a Scale and Text Scale picked for the device' do
    let(:spec_body) do
      <<~RUBY
        RSpec.describe 'Scale' do
          def title_size(**screen)
            trmnl.render(device: 'og_png', **screen).evaluate('parseFloat(getComputedStyle(document.querySelector(".title")).fontSize)')
          end

          def gap(**screen)
            trmnl.render(device: 'og_png', **screen).evaluate('document.querySelector(".gap").getBoundingClientRect().height')
          end

          it 'draws text larger at a larger Scale' do
            expect(title_size(scale: 'xxlarge')).to be > title_size
          end

          it 'draws spacing larger at a larger Scale' do
            expect(gap(scale: 'xxlarge')).to be > gap
          end

          it 'draws text larger at a larger Text Scale' do
            expect(title_size(text_scale: 'xlarge')).to be > title_size
          end

          it 'keeps spacing at a larger Text Scale' do
            expect(gap(text_scale: 'xlarge')).to eq(gap)
          end
        end
      RUBY
    end

    before do
      File.write(File.join(plugin_dir, 'src', 'full.liquid'),
                 '<div class="title">Hello</div><div class="gap p--8"></div>')
    end

    it 'scales text and spacing with Scale, and only text with Text Scale, as the Framework does' do
      expect(run_tests.first).to include('4 examples, 0 failures')
    end
  end

  context 'with boxes that cut what they hold' do
    let(:spec_body) do
      <<~'RUBY'
        RSpec.describe 'Overflow' do
          def overflowing(markup, device: { width: 800, height: 480 })
            trmnl.render(device:, data: { markup: }, transform: false).overflowing
          end

          def box(id, style, content) = %(<div id="#{id}" style="overflow: hidden; #{style}">#{content}</div>)

          let(:big_text) { 'width: 300px; height: 60px; font-family: Inter; font-size: 60px; line-height: 1' }

          it 'passes digits whose line is shorter than their font, when only empty space is cut' do
            expect(overflowing(box('digits', big_text, '12:45'))).to be_empty
          end

          it 'reports descenders that are cut' do
            expect(overflowing(box('gypsy', big_text, 'gypsy'))).to eq(['div#gypsy'])
          end

          it 'reports a small line cut below a big heading in the same box' do
            heading = '<div style="font-family: Inter; font-size: 60px; line-height: 1">Heading</div>'
            body = '<div style="font-size: 16px; line-height: 16px">Body</div>'
            expect(overflowing(box('shared', 'width: 400px; height: 68px', heading + body))).to eq(['div#shared'])
          end

          it 'reports a scrolling box inside a clipped box' do
            lines = (1..10).map { "line #{it}" }.join('<br>')
            scroller = %(<div id="scroller" style="overflow: auto; height: 100px; font-size: 16px">#{lines}</div>)
            expect(overflowing(box('outer', 'height: 100px', scroller))).to eq(['div#scroller'])
          end

          it 'passes text cut short with an ellipsis' do
            line = "<span>#{'a line longer than the screen, cut short ' * 5}</span>"
            expect(overflowing(box('ellipsis', 'width: 200px; white-space: nowrap; text-overflow: ellipsis', line)))
              .to be_empty
          end

          it 'passes text clamped to its first lines' do
            clamp = 'width: 200px; display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2'
            expect(overflowing(box('clamp', clamp, 'a long paragraph clamped to two lines ' * 5))).to be_empty
          end

          # The usual visually hidden pattern: a 1px box that clips its text, for screen readers only
          def visually_hidden(id, clip) = %(<div id="#{id}" style="position: absolute; width: 1px; height: 1px; ) +
                                          %(overflow: hidden; white-space: nowrap; #{clip}">Wednesday, October 7, 2026</div>)

          it 'passes text hidden with clip-path, as Tailwind and FullCalendar hide it for screen readers' do
            expect(overflowing(visually_hidden('label', 'clip-path: inset(50%)'))).to be_empty
          end

          it 'passes text hidden with clip, as Bootstrap hides it for screen readers' do
            expect(overflowing(visually_hidden('label', 'clip: rect(0 0 0 0)'))).to be_empty
          end

          context 'with a device the Framework scales' do
            def word_in_box(text, size, cut)
              word = %(<span style="font-size: #{size}px; letter-spacing: 4px; margin-right: -#{cut}px">#{text}</span>)
              overflowing(box('word', 'white-space: nowrap; width: max-content', word), device: 'v2')
            end

            it 'passes a word when only the space after its last letter is cut' do
              expect(word_in_box('Sat', 16, 3)).to be_empty
            end

            it "passes a word whose font's height is rounded up in layout" do
              expect(word_in_box('Oat milk', 12, 3)).to be_empty
            end

            it 'reports a word whose last letter is cut' do
              expect(word_in_box('Sat', 16, 9)).to eq(['div#word'])
            end

            it 'reports a child box cut by the border of its box' do
              child = '<div style="width: 96px; height: 20px"></div>'
              expect(overflowing(box('bordered', 'box-sizing: border-box; width: 100px; border: 4px solid', child), device: 'v2'))
                .to eq(['div#bordered'])
            end
          end

          context 'when a box hides a line on purpose' do
            let(:markup) { box('forecast', 'width: 60px; height: 20px; font-size: 16px; line-height: 20px', 'High 12° Low 4°') }
            let(:screen) { trmnl.render(device: { width: 800, height: 480 }, data: { markup: }, transform: false) }

            it 'reports the box' do
              expect(screen.overflowing).to eq(['div#forecast'])
            end

            it 'leaves out the box named in except:' do
              expect(screen.overflowing(except: '#forecast')).to be_empty
            end

            it 'passes have_no_overflow given the box in except:' do
              expect(screen).to have_no_overflow(except: '#forecast')
            end
          end
        end
      RUBY
    end

    before do
      File.write(File.join(plugin_dir, 'src', 'full.liquid'), '<div>{{ markup }}</div>')
    end

    it 'reports what is cut and passes what is cut on purpose, hidden for screen readers or only cuts empty space' do
      expect(run_tests.first).to include('15 examples, 0 failures')
    end
  end

  context 'with text on a device the Framework scales' do
    let(:spec_body) do
      <<~'RUBY'
        RSpec.describe 'Scaled text' do
          def cut_text(width, text = 'Sat', size = 16)
            word = %(<span style="font-size: #{size}px">#{text}</span>)
            markup = %(<div style="overflow: hidden; white-space: nowrap; width: #{width}">#{word}</div>)
            trmnl.render(device: 'v2', data: { markup: }, transform: false).cut_text
          end

          it 'passes a word in a box that just fits it' do
            expect(cut_text('max-content')).to be_empty
          end

          it "passes a word whose font's height is rounded up in layout" do
            expect(cut_text('max-content', 'Oat milk', 12)).to be_empty
          end

          it 'reports a word whose last letter is cut' do
            expect(cut_text('15px')).to eq(['"Sat" past the edge of the box that holds it'])
          end

          it 'reports a cut letter too large to measure at 20 times its size' do
            expect(cut_text('120px', 'M', 160)).to eq(['"M" past the edge of the box that holds it'])
          end
        end
      RUBY
    end

    before do
      File.write(File.join(plugin_dir, 'src', 'full.liquid'), '<div>{{ markup }}</div>')
    end

    it 'judges each letter by its own ink, not by one rounded to whole pixels and then scaled up' do
      expect(run_tests.first).to include('4 examples, 0 failures')
    end
  end

  context 'with text set close to other text' do
    let(:spec_body) do
      <<~'RUBY'
        RSpec.describe 'Overlap' do
          def overlapping(markup)
            trmnl.render(device: { width: 800, height: 480 }, data: { markup: }, transform: false).overlapping_text
          end

          def at(top, size, text) = %(<div style="position: absolute; left: 10px; top: #{top}px; font-family: Inter; ) +
                                    %(font-size: #{size}px; line-height: 1">#{text}</div>)

          it 'reports a name that touches the bottom of the line above' do
            quote = '<blockquote class="text--xxxlarge">artistic?</blockquote>'
            name = '<p class="text--xxlarge" style="margin-top: -40px; padding-left: 100px">Marge Simpson</p>'
            markup = %(<div class="layout layout--col layout--left layout--top">#{quote}#{name}</div>)
            screen = trmnl.render(device: 'v2', data: { markup: }, transform: false)
            expect(screen.overlapping_text).to eq(['"artistic?" and "Marge Simpson"'])
          end

          it 'passes a line set just under the descenders of the line above' do
            expect(overlapping(at(0, 60, 'gypsy') + at(62, 20, 'HOMER SIMPSON'))).to be_empty
          end

          it 'passes a unit tucked against a number without touching it' do
            number = '<span style="font-family: Inter; font-size: 120px; line-height: 1">12</span>'
            unit = '<span style="font-size: 20px; vertical-align: top">°C</span>'
            expect(overlapping("<div>#{number}#{unit}</div>")).to be_empty
          end
        end
      RUBY
    end

    before do
      File.write(File.join(plugin_dir, 'src', 'full.liquid'), '<div>{{ markup }}</div>')
    end

    it 'reports text whose ink touches and passes text that only sits close' do
      expect(run_tests.first).to include('3 examples, 0 failures')
    end
  end

  context 'when a test does not hold' do
    let(:spec_body) do
      "RSpec.describe('Greeting') { it('shows the name') { expect(trmnl.render(device: { width: 800, height: 480 }, " \
        "data: { name: 'Ada' })).to have_text('Grace') } }"
    end

    it 'names what it looked for, and exits with a failure' do
      expect(run_tests).to match([include('expected to find text "Grace"'), have_attributes(success?: false)])
    end
  end
end
