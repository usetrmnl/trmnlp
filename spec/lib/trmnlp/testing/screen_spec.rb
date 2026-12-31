# frozen_string_literal: true

require 'spec_helper'
require 'trmnlp/testing/screen'

RSpec.describe TRMNLP::Testing::Screen do
  subject(:screen) { described_class.new(html: '<p>hi</p>', device:, view: 'full', browser:, result: nil) }

  let(:device) { Struct.new(:name, :width, :height).new('og_png', 800, 480) }
  let(:browser) do
    Class.new do
      attr_reader :loaded, :captures, :visits

      def initialize = @captures = @visits = 0
      def load(screen) = @loaded = screen

      def on(_screen)
        @visits += 1
        yield self
      end

      def execute_script(script, *)
        case script
        when TRMNLP::Testing::Screen::DRAWN_DOM_SCRIPT then '<html><body><p class="layout">hi</p></body></html>'
        when TRMNLP::Testing::Screen::DRAWN_IMAGES_SCRIPT then []
        else { 'left' => 0, 'top' => 0, 'right' => 9, 'bottom' => 9, 'width' => 9, 'height' => 9 }
        end
      end

      def capture(_screen)
        @captures += 1
        '/tmp/screen.png'
      end
    end.new
  end

  it 'loads its page, and reads what is drawn' do
    expect([screen, browser.loaded]).to match([have_text('hi'), screen])
  end

  it 'takes no picture for a test that only reads the page' do
    screen.has_text?('hi')

    expect(browser.captures).to eq(0)
  end

  it 'takes the picture when it is asked for, once' do
    paths = [screen.png_path, screen.png_path]

    expect([paths, browser.captures]).to eq([['/tmp/screen.png', '/tmp/screen.png'], 1])
  end

  it 'does not go back to its page for what #measure read, so a later render can replace it' do
    screen.measure
    visits = browser.visits
    [screen.png_path, screen.layout_box, screen.drawn_images]

    expect([browser.visits, browser.captures]).to eq([visits, 1])
  end
end
