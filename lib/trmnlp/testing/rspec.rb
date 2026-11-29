# frozen_string_literal: true

# Loaded by `trmnlp test`: gives each example `trmnl`, Capybara's matchers and trmnlp's own.
require 'rspec/core'
require 'rspec/expectations'
require 'capybara/rspec/matchers' # after rspec/expectations, or its matchers lose .and and .or

require_relative '../../trmnlp'
require_relative '../browser_pool'
require_relative '../firefox_driver'
require_relative 'asset_cache'
require_relative 'browser'
require_relative 'certificate_authority'
require_relative 'ink_count'
require_relative 'page_server'
require_relative 'plugin'
require_relative 'report'
require_relative 'publishable_recipe'
require_relative 'snapshot'

module TRMNLP
  module Testing
    PLUGIN_DIR_ENV_KEY = 'TRMNLP_PLUGIN_DIR'
    # What a page draws when its data or one of its templates is missing.
    LEAKED_TEXT_PATTERN = Regexp.union(/Missing template|Liquid (?:syntax )?error|Large payload received/,
                                       /\bundefined\b|\bNaN\b|\bnull\b|\[object Object\]|\{\{|\{%/)

    def self.plugin_dir = ENV.fetch(PLUGIN_DIR_ENV_KEY, Dir.pwd)

    def self.authority
      @authority ||= CertificateAuthority.new.tap { |authority| at_exit { authority.remove } }
    end

    def self.browser_pool
      @browser_pool ||= BrowserPool.new(driver_factory: FirefoxDriver.method(:build), max_size: 1)
    end

    def self.asset_cache
      @asset_cache ||= AssetCache.new(dir: Paths.new(plugin_dir).cache_dir.join('assets')).start
                                 .tap { |cache| at_exit { cache.stop } }
    end

    def self.page_server
      @page_server ||= PageServer.new.start.tap { |server| at_exit { server.stop } }
    end

    module Helpers
      def trmnl = @trmnl ||= Plugin.new(Testing.plugin_dir, browser: trmnl_browser, authority: Testing.authority)

      def trmnl_browser
        @trmnl_browser ||= Browser.new(pool: Testing.browser_pool, page_server: Testing.page_server,
                                       asset_cache: Testing.asset_cache)
      end
    end
  end
end

RSpec::Matchers.define :have_no_overflow do |except: nil|
  match { |screen| screen.overflowing(except:).empty? }
  failure_message do |screen|
    "expected nothing to overflow on #{screen.inspect}, but: #{screen.overflowing(except:).join(', ')}"
  end
end

# TRMNL gives a transform 5 seconds and 128 MB (help.trmnl.com, Serverless).
RSpec::Matchers.define :stay_within_serverless_limits do
  match { |run| run.duration_ms.to_i <= 5000 && run.max_memory_mb.to_f <= 128 }
  failure_message do |run|
    "expected the transform to stay within 5000 ms and 128 MB, but it took #{run.duration_ms} ms " \
      "and #{run.max_memory_mb} MB"
  end
end

RSpec::Matchers.define :have_no_leaked_text do
  match { |screen| screen.text.scan(TRMNLP::Testing::LEAKED_TEXT_PATTERN).empty? }
  failure_message do |screen|
    leaked = screen.text.scan(TRMNLP::Testing::LEAKED_TEXT_PATTERN).uniq
    "expected no leaked values on #{screen.inspect}, but it shows: #{leaked.join(', ')}"
  end
end

RSpec::Matchers.define :have_no_transform_error do
  match { |screen| screen.result.error.nil? }
  failure_message { |screen| "expected the transform to run without error, but: #{screen.result.error}" }
end

# A request no mock answers gets status 599, which draws the plugin's error screen as if its API failed.
RSpec::Matchers.define :have_a_mock_for_every_request do
  def unmocked(run) = run.requests.reject { it[:mocked] }.map { "#{it[:method]} #{it[:url].split('?', 2).first}" }.uniq

  match { |run| unmocked(run).empty? }
  failure_message do |run|
    "expected a mock for every request, but none answers: #{unmocked(run).join(', ')}. " \
      'Add them to tests/mocks.json; without one the screen shows the error state.'
  end
end

# Dark mode recolors the Framework's text and lines; anything drawn in a fixed black stays black on the black screen.
RSpec::Matchers.define :keep_the_content_of do |light|
  match do |dark|
    @light, @dark = [light, dark].map { TRMNLP::Testing::InkCount.new(it.png_path, area: content_box(it)).pixels }
    @light.zero? || @dark >= @light * TRMNLP::Testing::DARK_MODE_MIN_INK_KEPT
  end
  # The layout only: a mashup slot's frame is too faint to count on white but stands out on black.
  def content_box(screen) = screen.has_css?('.layout', wait: false) ? screen.box('.layout') : nil

  failure_message do |dark|
    "expected #{dark.inspect} in dark mode to keep its content, but it keeps #{(100 * @dark / @light).round}% of " \
      "it (#{@dark} of #{@light} pixels that stand out): text, lines or icons drawn in a fixed black (#000, black) " \
      'stay black on the black screen. Use currentColor or Framework classes.'
  end
end

# Each image, SVG and canvas that stands out in light mode must still show in dark mode.
RSpec::Matchers.define :keep_each_image_of do |light|
  def ink(screen, box) = TRMNLP::Testing::InkCount.new(screen.png_path, area: box).pixels

  def lost_images(light, dark)
    light.drawn_images.zip(dark.drawn_images).filter_map do |(name, light_box), (dark_name, dark_box)|
      next unless name == dark_name

      light_ink = ink(light, light_box)
      lost = light_ink >= TRMNLP::Testing::DARK_MODE_MIN_LIGHT_IMAGE_INK_PIXELS &&
             ink(dark, dark_box) < light_ink * TRMNLP::Testing::DARK_MODE_MIN_IMAGE_INK_KEPT
      "#{name} at #{light_box.left.round},#{light_box.top.round}" if lost
    end
  end

  match { |dark| (@lost = lost_images(light, dark)).empty? }
  failure_message do |dark|
    "expected #{dark.inspect} in dark mode to keep each image, but #{@lost.join(', ')} shows nothing in dark " \
      'mode: it is drawn in a fixed black (#000, black). Use currentColor, or image--adaptive on an <img>.'
  end
end

RSpec::Matchers.define :have_no_text_clamped_with_room_to_spare do
  match { |screen| screen.clamped_with_room.empty? }
  failure_message do |screen|
    "expected no text cut short with room to spare on #{screen.inspect}, but it cuts: " \
      "#{screen.clamped_with_room.join('; ')}."
  end
end

RSpec::Matchers.define :have_no_overlapping_text do
  match { |screen| screen.overlapping_text.empty? }
  failure_message do |screen|
    "expected no text drawn over other text on #{screen.inspect}, but it draws #{screen.overlapping_text.join('; ')} " \
      'over each other.'
  end
end

# Text a box or the screen's edge hides, or that runs under the title bar: the reader sees part of it or none.
RSpec::Matchers.define :have_no_cut_text do
  match { |screen| screen.cut_text.empty? }
  failure_message do |screen|
    "expected no text cut by its box or the title bar on #{screen.inspect}, but it draws " \
      "#{screen.cut_text.join('; ')}."
  end
end

# A layout with no ink is a blank screen: a capture taken before the page drew, or images that never loaded.
RSpec::Matchers.define :have_ink do
  match do |screen|
    TRMNLP::Testing::InkCount.new(screen.png_path, area: inside_corners(screen)).pixels.positive?
  end

  # The layout without the view's rounded corners, which stand out on a 1-bit mashup.
  def inside_corners(screen)
    return unless screen.has_css?('.layout', wait: false)

    box = screen.box('.layout')
    inset = screen.evaluate("parseFloat(getComputedStyle(document.querySelector('.view')).borderRadius) || 0").ceil
    TRMNLP::Testing::Screen::Box.new(left: box.left + inset, top: box.top + inset, right: box.right - inset,
                                     bottom: box.bottom - inset, width: box.width - (2 * inset),
                                     height: box.height - (2 * inset))
  end

  failure_message do |screen|
    "expected #{screen.inspect} to draw its content, but it draws nothing in its layout: the screen is blank."
  end
end

RSpec::Matchers.define :have_no_problems do
  match { |screen| screen.problems.empty? }
  failure_message { |screen| "expected no problems on #{screen.inspect}, but: #{screen.problems.join('; ')}" }
end

# A QR code that scans in the PNG; with a String or Regexp, one that reads as it.
RSpec::Matchers.define :have_qr_code do |text = nil, within: nil|
  match do |screen|
    @found = screen.qr_codes(within:)
    text ? @found.any? { text === it } : @found.any? # rubocop:disable Style/CaseEquality -- a String or a Regexp
  end
  failure_message do |screen|
    wanted = text ? "a QR code reading #{text.inspect}" : 'a QR code that scans'
    place = within ? " in #{within}" : ''
    "expected #{wanted}#{place} on #{screen.inspect}, but " \
      "#{@found.empty? ? 'none scans' : "found #{@found.map(&:inspect).join(', ')}"}"
  end
  failure_message_when_negated { |screen| "expected no QR code on #{screen.inspect}, but found #{@found.inspect}" }
end

RSpec::Matchers.define :fit_image_size_limit do
  match { |screen| screen.png_bytes.bytesize <= screen.device.image_size_limit.to_i }
  failure_message do |screen|
    "expected the #{screen.device.name} PNG to fit #{screen.device.image_size_limit} bytes, " \
      "but it is #{screen.png_bytes.bytesize}"
  end
end

RSpec::Matchers.define :match_snapshot do |name = nil|
  match do |screen|
    example = RSpec.current_example
    name ||= [example.full_description, screen.device.name, screen.view].join(' ').downcase.gsub(/[^a-z0-9]+/, '-')
    dir = File.join(TRMNLP::Testing.plugin_dir, 'tests', 'snapshots')
    @mismatch = TRMNLP::Testing::Snapshot.new(screen, name:, dir:).mismatch
    @mismatch.nil?
  end
  failure_message { @mismatch }
end

RSpec.configure do |config|
  if (report_dir = ENV.fetch('TRMNLP_REPORT_DIR', nil))
    TRMNLP::Testing::Report.current = TRMNLP::Testing::Report.new(report_dir)
    config.reporter.register_listener(TRMNLP::Testing::Report.current, :example_passed, :example_failed,
                                      :example_pending, :close)
  end

  config.include Capybara::RSpecMatchers
  config.include TRMNLP::Testing::Helpers
  config.after { @trmnl_browser&.release }
end
