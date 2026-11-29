# frozen_string_literal: true

require 'tmpdir'
require 'spec_helper'
require 'trmnlp/paths'
require 'trmnlp/lint/source'
require 'trmnlp/lint/checks/framework_elements_used'

RSpec.describe TRMNLP::Lint::Checks::FrameworkElementsUsed do
  subject(:check) { described_class.new(source) }

  let(:root) { Pathname(Dir.mktmpdir) }
  let(:source) { TRMNLP::Lint::Source.new(config: nil, paths: TRMNLP::Paths.new(root)) }

  before do
    root.join('src').mkpath
    root.join('src/settings.yml').write("name: Test\n")
    root.join('src/full.liquid').write(markup)
  end

  after { FileUtils.remove_entry(root) }

  describe '#issues' do
    context 'when a <style> block draws the text without a framework element' do
      let(:markup) { '<style>.big { font-size: 40px }</style><div class="big">72°</div>' }

      it 'reports the issue' do
        expect(check.issues).not_to be_empty
      end
    end

    context 'when the text uses a framework element with a prefix' do
      let(:markup) { '<style>.big { color: black }</style><div class="lg:value--xlarge">72°</div>' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when the only framework element is the title in the title bar' do
      let(:markup) do
        '<style>.big { font-size: 40px }</style><div class="layout"><div class="big">72°</div></div>' \
          '<div class="title_bar"><span class="title">Weather</span></div>'
      end

      it 'reports the issue' do
        expect(check.issues).not_to be_empty
      end
    end

    context 'when the framework element is named in a Liquid string' do
      let(:markup) do
        '<style>.row { gap: 4px }</style>{% assign size = "value--large" %}<div class="{{ size }}">72°</div>' \
          '<div class="title_bar"><span class="title">Weather</span></div>'
      end

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when a script names the framework element' do
      let(:markup) do
        '<style>.row { gap: 4px }</style><div id="t"></div><div class="title_bar"><span class="title">W</span></div>' \
          '<script>t.innerHTML = `<span class="label lg:label--large">72°</span>`</script>'
      end

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when the only <style> block is inside a Liquid comment' do
      let(:markup) { '{% comment %}<style>.big { font-size: 40px }</style>{% endcomment %}<div class="big">72°</div>' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when the markup draws images and no text' do
      let(:markup) { '<style>.art { transform: rotate(-90deg) }</style><div class="art bg-month"></div><!-- art -->' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when the markup draws images and a title bar' do
      let(:markup) do
        '<style>.art { transform: rotate(-90deg) }</style><div class="layout"><div class="art"></div></div>' \
          '<div class="title_bar"><span class="title">Calendar</span></div>'
      end

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when a script writes the text' do
      let(:markup) do
        '<style>.big { font-size: 40px }</style><div id="t" class="big"></div><script>t.textContent = "72°"</script>'
      end

      it 'reports the issue' do
        expect(check.issues).not_to be_empty
      end
    end

    context 'when the markup has no <style> block' do
      let(:markup) { '<div class="big">72°</div>' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end
  end
end
