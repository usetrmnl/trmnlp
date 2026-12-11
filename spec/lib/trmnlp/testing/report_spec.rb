# frozen_string_literal: true

require 'json'
require 'mini_magick'
require 'spec_helper'
require 'tmpdir'
require 'trmnlp/firefox_driver'
require 'trmnlp/testing/report'

RSpec.describe TRMNLP::Testing::Report do
  subject(:report) { described_class.new(dir) }

  let(:dir) { Dir.mktmpdir('trmnlp-report-') }
  let(:png) { File.join(Dir.mktmpdir, 'screen.png').tap { File.binwrite(it, 'png', perm: 0o600) } }
  let(:device) { Struct.new(:name, :width, :height).new('og_png', 800, 480) }
  let(:screen) do
    double('screen', png_path: png, device:, view: 'full', problems: ['failed to load https://x.test/a.png'],
                     evaluate: [{ 'tag' => 'span', 'x' => 1, 'y' => 2, 'w' => 30, 'h' => 10 }],
                     asset_swaps: [{ url: 'https://x.test/a.png', target: 'local.png', kind: 'override' }])
  end
  let(:run) do
    request = { method: 'GET', url: 'https://api.test/a', status: 200, via: :transform, aborted: false }
    double('run', duration_ms: 120, max_memory_mb: 40.5, error: nil, requests: [request])
  end
  let(:passed) { notification('shows the weather', :passed) }
  let(:failed) { notification('keeps its state', :failed, message: 'expected 5, got 4') }

  def notification(description, status, message: nil)
    example = double('example', id: "./tests/x_spec.rb[1:#{description.size}]", full_description: description,
                                location: './tests/x_spec.rb:3', execution_result: double(status:),
                                exception: message && RuntimeError.new(message))
    double('notification', example:)
  end

  def example_running(notification, &)
    allow(RSpec).to receive(:current_example).and_return(notification.example)
    yield
  end

  before { stub_const('ENV', ENV.to_h.except('GITHUB_STEP_SUMMARY')) }
  after { FileUtils.remove_entry(dir) }

  context 'when parallel_tests runs it in its second process' do
    before do
      stub_const('ENV', ENV.to_h.merge('TEST_ENV_NUMBER' => '2'))
      report.close(nil)
    end

    after { FileUtils.remove_entry("#{dir}2") }

    it 'writes to a folder of its own, so the processes do not overwrite each other' do
      expect(File).to exist(File.join("#{dir}2", 'report.json'))
    end
  end

  context 'with a screen and a transform run recorded' do
    before do
      example_running(passed) { report.record_screen(screen) }
      example_running(failed) { report.record_run(run) }
      report.example_passed(passed)
      report.example_failed(failed)
      report.close(nil)
    end

    let(:json) { JSON.parse(File.read(File.join(dir, 'report.json'))) }

    it 'writes every example with its status' do
      expect(json['examples'].map { it.values_at('description', 'status') })
        .to eq([['shows the weather', 'passed'], ['keeps its state', 'failed']])
    end

    it "keeps a failure's message" do
      expect(json['examples'].last['message']).to eq('expected 5, got 4')
    end

    it "copies a screen's PNG others can read, though the screen is private to its run" do
      expect(File.stat(File.join(dir, 'images/1.png')).mode & 0o044).to eq(0o044)
    end

    it "copies a screen's PNG beside the report, with its outlines and problems" do
      shown = json['examples'].first['screens'].first

      expect([File.exist?(File.join(dir, shown['image'])), shown['outlines'].size, shown['problems']])
        .to eq([true, 1, ['failed to load https://x.test/a.png']])
    end

    it "records a transform run's time, memory and requests" do
      expect(json['examples'].last['runs'].first)
        .to include('duration_ms' => 120, 'max_memory_mb' => 40.5, 'requests' => [include('url' => 'https://api.test/a')])
    end

    it 'writes a page that shows the screens' do
      expect(File.read(File.join(dir, 'index.html'))).to include('shows the weather', 'images/1.png', 'og_png · full')
    end

    it 'records each asset substitution in JSON' do
      expect(json['examples'].first['screens'].first['asset_swaps'])
        .to include('url' => 'https://x.test/a.png', 'target' => 'local.png', 'kind' => 'override')
    end

    it 'shows each asset substitution on the report page' do
      expect(File.read(File.join(dir, 'index.html'))).to include('override: https://x.test/a.png → local.png')
    end
  end

  def screen_on(name, width, height, view: 'full')
    path = File.join(Dir.mktmpdir, "#{name}.png")
    MiniMagick.convert { it << '-size' << "#{width}x#{height}" << 'xc:white' << path }
    double('screen', png_path: path, device: Struct.new(:name, :width, :height).new(name, width, height),
                     view:, problems: [], evaluate: [], asset_swaps: [])
  end

  context 'with two examples, opened in a wide window' do
    let(:window_width) { 1920 }
    let(:driver) { TRMNLP::FirefoxDriver.build.tap { it.manage.window.resize_to(window_width, 1200) } }

    before do
      example_running(passed) do
        report.record_screen(screen_on('og_png', 800, 480))
        report.record_screen(screen_on('og_png', 800, 480))
      end
      example_running(failed) { report.record_screen(screen_on('og_png', 400, 240)) }
      report.example_passed(passed)
      report.example_failed(failed)
      report.close(nil)
      driver.navigate.to("file://#{File.join(dir, 'index.html')}")
    end

    after { TRMNLP::FirefoxDriver.quit(driver) }

    def rows(selector)
      driver.execute_script("return document.querySelectorAll('#{selector}')").map { it.rect.y }.uniq.size
    end

    it "puts an example's screens side by side" do
      expect(rows('section:first-child figure')).to eq(1)
    end

    it 'puts the examples side by side' do
      expect(rows('section')).to eq(1)
    end

    it 'draws each screen at its own size, up to 640px wide' do
      expect(driver.execute_script("return [...document.querySelectorAll('.frame img')].map((i) => i.offsetWidth)"))
        .to eq([640, 640, 400])
    end

    context 'when the window is narrower than a screen' do
      let(:window_width) { 500 }

      it 'keeps each screen inside its frame, under its outlines' do
        overflow = 'return [...document.querySelectorAll(".frame")].map((f) => ' \
                   'f.querySelector("img").offsetWidth - f.clientWidth)'

        expect(driver.execute_script(overflow)).to all(eq(0))
      end
    end
  end

  it 'lists an asset swap once though every screen of the example made it' do
    example_running(passed) { 2.times { report.record_screen(screen) } }
    report.example_passed(passed)
    report.close(nil)

    expect(File.read(File.join(dir, 'index.html')).scan('override: https://x.test/a.png → local.png').size).to eq(1)
  end

  context 'with the full view drawn on TRMNL OG and TRMNL X in landscape' do
    before do
      example_running(passed) do
        [screen_on('og_plus', 400, 300, view: 'quadrant'), screen_on('og_plus', 480, 800),
         screen_on('og_plus', 800, 480), screen_on('v2', 1872, 1404),
         screen_on('v2', 936, 702, view: 'quadrant')].each { report.record_screen(it) }
      end
      report.example_passed(passed)
      report.close(nil)
    end

    let(:json) { JSON.parse(File.read(File.join(dir, 'report.json'))) }

    it 'puts the two side by side at the same height, so a reviewer sees how much of the X the content fills' do
      expect(MiniMagick::Image.open(File.join(dir, json['og_vs_x'])).dimensions).to eq([800 + 640, 480])
    end

    it 'puts each other view drawn on both side by side too, at the same height' do
      expect(MiniMagick::Image.open(File.join(dir, 'og-vs-x-quadrant.png')).dimensions).to eq([640 + 640, 480])
    end

    it 'shows the side by side image first on the page' do
      page = File.read(File.join(dir, 'index.html'))

      expect(page.index('og-vs-x.png')).to be < page.index('images/1.png')
    end
  end

  it 'leaves out the side by side image without a full view on TRMNL X' do
    example_running(passed) { report.record_screen(screen) }
    report.close(nil)

    expect(JSON.parse(File.read(File.join(dir, 'report.json')))['og_vs_x']).to be_nil
  end

  context 'under GitHub Actions' do
    let(:summary) { File.join(dir, 'summary.md') }

    before do
      stub_const('ENV', ENV.to_h.merge('GITHUB_STEP_SUMMARY' => summary))
      report.example_passed(passed)
      report.example_failed(failed)
      report.close(nil)
    end

    it 'adds the counts and the failures to the step summary' do
      expect(File.read(summary)).to include('1 passed, 1 failed', 'keeps its state')
    end
  end

  it 'leaves out a run whose transform did not run' do
    example_running(passed) { report.record_run(double('run', duration_ms: nil)) }
    report.example_passed(passed)
    report.close(nil)

    expect(JSON.parse(File.read(File.join(dir, 'report.json')))['examples'].first['runs']).to be_empty
  end

  it 'records nothing outside an example' do
    allow(RSpec).to receive(:current_example).and_return(nil)
    report.record_screen(screen)
    report.close(nil)

    expect(JSON.parse(File.read(File.join(dir, 'report.json')))['examples']).to be_empty
  end
end
