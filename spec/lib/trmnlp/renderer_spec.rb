# frozen_string_literal: true

require 'spec_helper'

RSpec.describe TRMNLP::Renderer do
  subject(:renderer) { described_class.new(config:, paths:, user_data_assembler:) }

  let(:root_dir) { File.join(__dir__, '../../fixtures') }
  let(:paths) { TRMNLP::Paths.new(root_dir) }
  let(:config) { TRMNLP::Config.new(paths) }
  let(:transform_pipeline) { TRMNLP::TransformPipeline.new(config:, paths:) }
  let(:user_data_assembler) { TRMNLP::UserDataAssembler.new(config:, paths:, transform_pipeline:) }

  describe '#render_full_page' do
    # The fixtures plugin has no src/*.liquid, so the Liquid step falls back
    # to "Missing template: ..." — but the full ERB pipeline still runs.
    let(:rendered) { renderer.render_full_page('full') }

    it 'returns the ERB-rendered HTML containing the liquid fallback' do
      expect(rendered).to include('Missing template:')
      expect(rendered).to include('src/full.liquid')
    end

    it 'wires the view name into the ERB binding' do
      expect(rendered).to include('view--full')
    end

    it 'defines window.I18n.andXMore' do
      expect(rendered).to include('window.I18n = { andXMore:')
    end

    it 'signals when Highcharts has drawn, which the PNG capture waits for' do
      expect(rendered).to include('window.TRMNL_HIGHCHARTS_DONE = true')
    end

    it 'loads the Framework script as a module, as TRMNL does' do
      expect(rendered).to match(%r{<script type="module" src="[^"]+/plugins\.js"></script>})
    end

    it 'links the stylesheet of a picked theme' do
      allow(config.plugin).to receive(:framework_version).and_return(TRMNLP::FrameworkVersion.new('3.4.0'))

      expect(renderer.render_full_page('full', theme: 'dark')).to include('https://trmnl.com/css/3.4.0/themes/dark-theme.css')
    end
  end

  describe '#render_liquid_template' do
    it 'refuses merge variables over 100 kB, as TRMNL does' do
      allow(paths).to receive(:template).and_return(Pathname.new(__FILE__))
      allow(user_data_assembler).to receive(:call).and_return('blob' => 'x' * (100 * 1024))

      expect { renderer.send(:render_liquid_template, 'full') }
        .to raise_error(TRMNLP::RenderError, /Large payload received \(\d+ bytes\), should be less than 100kb/)
    end

    it 'draws the shared markup alone when the view has no file, as TRMNL does' do
      shared = Pathname.new(Dir.mktmpdir).join('shared.liquid')
      shared.write('<p>shared {{ 1 | plus: 1 }}</p>')
      allow(paths).to receive(:shared_template).and_return(shared)

      expect(renderer.send(:render_liquid_template, 'nonexistent')).to eq('<p>shared 2</p>')
    end

    context 'when the process locale is not UTF-8' do
      around do |example|
        previous = Encoding.default_external
        Encoding.default_external = Encoding::US_ASCII
        example.run
      ensure
        Encoding.default_external = previous
      end

      it 'draws a template with non-ASCII text' do
        shared = Pathname.new(Dir.mktmpdir).join('shared.liquid')
        shared.write('<p>Pêche — über ły</p>', encoding: 'UTF-8')
        allow(paths).to receive(:shared_template).and_return(shared)

        expect(renderer.send(:render_liquid_template, 'nonexistent')).to eq('<p>Pêche — über ły</p>')
      end
    end

    it 'raises RenderError when the template is missing' do
      expect { renderer.send(:render_liquid_template, 'nonexistent') }
        .to raise_error(TRMNLP::RenderError, /Missing template/)
    end

    it 'names the missing file from the plugin folder, not from the computer it runs on' do
      expect { renderer.send(:render_liquid_template, 'nonexistent') }
        .to raise_error(TRMNLP::RenderError, 'Missing template: src/nonexistent.liquid')
    end

    context 'with a third-party plugin' do
      subject(:renderer) { described_class.new(config:, paths:, user_data_assembler:, third_party_markup:) }

      let(:third_party_markup) do
        instance_double(TRMNLP::ThirdPartyMarkup,
                        call: { 'full' => '<p>{{ temp }} {{ trmnl.user.name }}</p>', 'quadrant' => nil,
                                'merge_variables' => { 'temp' => 12 } })
      end

      it "draws the plugin's markup for the device with its merge variables only, as TRMNL does" do
        expect(renderer.send(:render_liquid_template, 'full', device: { 'width' => 800 })).to eq('<p>12 </p>')
      end

      it 'draws the shared markup before the view, as TRMNL does' do
        allow(third_party_markup).to receive(:call)
          .and_return('full' => '<p>{{ t }}</p>', 'shared' => '{% assign t = "S" %}', 'merge_variables' => {})

        expect(renderer.send(:render_liquid_template, 'full')).to eq('<p>S</p>')
      end

      it 'says a view the plugin left out is not available, as TRMNL does' do
        expect(renderer.send(:render_liquid_template, 'quadrant')).to include('Quadrant view not available.')
      end
    end
  end

  describe '#screen_classes' do
    it 'adds the TRMNL font a new device renders with' do
      expect(renderer.screen_classes).to eq('screen screen--fonts-trmnl')
    end

    it 'keeps a font the picker chose' do
      expect(renderer.screen_classes('screen screen--fonts-classic')).to eq('screen screen--fonts-classic')
    end

    it 'appends screen--no-bleed when no_screen_padding is enabled' do
      allow(config.plugin).to receive(:no_screen_padding).and_return('yes')
      expect(renderer.screen_classes).to eq('screen screen--no-bleed screen--fonts-trmnl')
    end

    it 'adds both dark mode classes when the plugin settings enable dark mode' do
      allow(config.plugin).to receive(:dark_mode).and_return('yes')
      expect(renderer.screen_classes).to eq('screen screen--dark-mode dark-mode screen--fonts-trmnl')
    end

    it 'drops the screen--1x the picker adds, which a device render never has' do
      expect(renderer.screen_classes('screen screen--1x')).to eq('screen screen--fonts-trmnl')
    end

    it 'adds a known theme' do
      expect(renderer.screen_classes('screen', theme: 'dark')).to eq('screen screen--fonts-trmnl screen--theme-dark')
    end

    it 'ignores an unknown theme' do
      expect(renderer.screen_classes('screen', theme: '"><script>')).to eq('screen screen--fonts-trmnl')
    end

    it 'adds a picked Scale' do
      expect(renderer.screen_classes('screen', scale: 'xxlarge'))
        .to eq('screen screen--fonts-trmnl screen--scale-xxlarge')
    end

    it 'adds a picked Text Scale' do
      expect(renderer.screen_classes('screen', text_scale: 'large'))
        .to eq('screen screen--fonts-trmnl screen--text-scale-large')
    end

    it 'adds no class for the regular Scale and Text Scale, as TRMNL does' do
      expect(renderer.screen_classes('screen', scale: 'regular', text_scale: 'regular'))
        .to eq(renderer.screen_classes('screen'))
    end

    it 'ignores an unknown Scale or Text Scale' do
      expect(renderer.screen_classes('screen', scale: 'huge', text_scale: '"><script>'))
        .to eq('screen screen--fonts-trmnl')
    end

    it 'adds the bare dark-mode class Framework 1.x inverts on to a picked dark mode' do
      expect(renderer.screen_classes('screen screen--dark-mode'))
        .to eq('screen screen--dark-mode dark-mode screen--fonts-trmnl')
    end
  end

  describe '#and_x_more' do
    it 'answers the English phrase by default' do
      expect(renderer.and_x_more).to eq(%w[And more])
    end

    it "answers the phrase for the user's locale" do
      allow(config.project).to receive(:user_data_overrides).and_return('trmnl' => { 'user' => { 'locale' => 'nl' } })

      expect(renderer.and_x_more).to eq(['En nog', 'more'])
    end

    it 'falls back to the language of a regional locale' do
      allow(config.project).to receive(:user_data_overrides)
        .and_return('trmnl' => { 'user' => { 'locale' => 'de-CH' } })

      expect(renderer.and_x_more).to eq(%w[und weitere])
    end
  end

  describe '#framework' do
    it 'reads the framework version from the plugin config' do
      framework = TRMNLP::FrameworkVersion.new('latest')
      allow(config.plugin).to receive(:framework_version).and_return(framework)
      expect(renderer.framework).to be(framework)
    end
  end
end
