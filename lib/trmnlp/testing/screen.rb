# frozen_string_literal: true

require 'capybara'
require 'delegate'
require 'nokogiri'

require_relative 'qr_scanner'
require_relative 'text_ink'

module TRMNLP
  module Testing
    # A rendered view, as Firefox drew it. Capybara's finders and matchers (have_text, have_css, within...)
    # work on the DOM after the Framework's scripts ran; #box, #evaluate and #overflowing ask the live page.
    class Screen < SimpleDelegator
      Box = Data.define(:left, :top, :right, :bottom, :width, :height)

      # inkOf(box, glyph, style): the edges of a glyph's ink, for the scripts that look for text a box cuts.
      GLYPH_INK_SCRIPT = File.read(File.join(__dir__, 'glyph_ink.js')).freeze

      # Every element drawn past the screen's edge, and every box that cuts a child box or a glyph's ink.
      OVERFLOW_SCRIPT = GLYPH_INK_SCRIPT + <<~JS
        const except = arguments[0];
        const screen = document.documentElement.getBoundingClientRect();
        const describe = (el) => el.tagName.toLowerCase() + (el.id ? '#' + el.id : '') +
          (el.classList.length ? '.' + [...el.classList].join('.') : '');
        const clips = (el) => getComputedStyle(el).overflow !== 'visible';
        const truncatesOnPurpose = (style) => style.textOverflow === 'ellipsis' || style.webkitLineClamp !== 'none';
        const drawn = (rect) => rect.width > 0 || rect.height > 0;
        // The usual visually hidden pattern (Tailwind's sr-only, Bootstrap's visually-hidden): a clip that leaves
        // nothing of the box, so the text is there for screen readers and draws nothing.
        const clipsEverything = (style) => style.clipPath === 'inset(50%)' ||
          (['absolute', 'fixed'].includes(style.position) && style.clip === 'rect(0px, 0px, 0px, 0px)');
        const visuallyHidden = (el) => {
          for (let node = el; node; node = node.parentElement) {
            if (clipsEverything(getComputedStyle(node))) return true;
          }
          return false;
        };
        const insideTruncation = (el) => {
          for (let parent = el.parentElement; parent; parent = parent.parentElement) {
            if (truncatesOnPurpose(getComputedStyle(parent))) return true;
          }
          return false;
        };
        const clippedOnlyBy = (node, el) => {
          for (let parent = node.parentElement; parent !== el; parent = parent.parentElement) {
            if (clips(parent)) return false;
          }
          return true;
        };
        const inlineBox = (el) => getComputedStyle(el).display === 'inline' &&
          !(el instanceof HTMLImageElement || el instanceof SVGSVGElement || el instanceof HTMLCanvasElement);
        const glyphRects = (el) => {
          const found = [];
          const range = document.createRange();
          const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
          for (let node = walker.nextNode(); node; node = walker.nextNode()) {
            if (!node.data.trim() || !clippedOnlyBy(node, el) || node.parentElement instanceof SVGElement) continue;
            const style = getComputedStyle(node.parentElement);
            for (let start = 0; start < node.data.length;) {
              const end = start + String.fromCodePoint(node.data.codePointAt(start)).length;
              const glyph = node.data.slice(start, end);
              if (glyph.trim()) {
                range.setStart(node, start);
                range.setEnd(node, end);
                [...range.getClientRects()].filter(drawn).forEach((rect) => found.push(inkOf(rect, glyph, style)));
              }
              start = end;
            }
          }
          return found;
        };
        const cutsChildOrGlyph = (el) => {
          const box = el.getBoundingClientRect();
          // clientLeft and the like are CSS pixels, but a rect is in the pixels of the screen the Framework scales.
          const view = el.closest('.view');
          const pixelRatio = view.getBoundingClientRect().width / view.offsetWidth;
          const left = box.left + el.clientLeft * pixelRatio;
          const top = box.top + el.clientTop * pixelRatio;
          const right = box.right - (el.offsetWidth - el.clientWidth - el.clientLeft) * pixelRatio;
          const bottom = box.bottom - (el.offsetHeight - el.clientHeight - el.clientTop) * pixelRatio;
          const crossesBoxEdge = (rect) => rect.left < left - 1 || rect.top < top - 1 ||
            rect.right > right + 1 || rect.bottom > bottom + 1;
          const children = [...el.querySelectorAll('*')].filter((child) => clippedOnlyBy(child, el) && !inlineBox(child))
            .map((child) => child.getBoundingClientRect()).filter(drawn);
          return children.some(crossesBoxEdge) || glyphRects(el).some(crossesBoxEdge);
        };
        return [...document.querySelectorAll('.view *')].filter((el) => {
          const box = el.getBoundingClientRect();
          if (!drawn(box) || insideTruncation(el) || visuallyHidden(el) || (except && el.closest(except))) return false;
          const outside = box.right > screen.right + 1 || box.bottom > screen.bottom + 1 || box.left < -1 || box.top < -1;
          const style = getComputedStyle(el);
          const overflows = el.scrollWidth > el.clientWidth + 1 || el.scrollHeight > el.clientHeight + 1;
          return outside || (clips(el) && !truncatesOnPurpose(style) && overflows && cutsChildOrGlyph(el));
        }).map(describe);
      JS

      # Each element the Framework clamped although its full text fits on one line of the width its parent gives it.
      CLAMPED_WITH_ROOM_SCRIPT = <<~JS
        const textMeasuringContext = document.createElement('canvas').getContext('2d');
        const px = (value) => parseFloat(value) || 0;
        const sharesItsRow = (style) => style.display.includes('grid') ||
          (style.display.includes('flex') && !style.flexDirection.startsWith('column'));
        const fullTextWidth = (el, text) => {
          const style = getComputedStyle(el);
          textMeasuringContext.font = `${style.fontStyle} ${style.fontWeight} ${style.fontSize} ${style.fontFamily}`;
          const shown = style.textTransform === 'uppercase' ? text.toUpperCase() : text;
          return textMeasuringContext.measureText(shown).width + px(style.letterSpacing) * shown.length +
            px(style.paddingLeft) + px(style.paddingRight) + px(style.marginLeft) + px(style.marginRight);
        };
        return [...document.querySelectorAll('.view [data-clamp-original]')].filter((el) => {
          const original = el.getAttribute('data-clamp-original').trim();
          const parent = el.parentElement;
          if (!original || el.innerText.trim() === original || !el.getClientRects().length || !parent) return false;
          const parentStyle = getComputedStyle(parent);
          if (sharesItsRow(parentStyle)) return false;
          const room = parent.clientWidth - px(parentStyle.paddingLeft) - px(parentStyle.paddingRight);
          return fullTextWidth(el, original) <= room - 2;
        }).map((el) => `"${el.innerText.trim()}" (all of "${el.getAttribute('data-clamp-original').trim()}" fits)`);
      JS

      # Pairs of text near enough to touch, and text drawn under the title bar. TextInk decides which pairs touch.
      OVERLAPPING_TEXT_SCRIPT = File.read(File.join(__dir__, 'overlapping_text.js')).freeze

      # Text whose glyphs reach past a box that hides its overflow, past the screen, or below the title bar's top.
      CUT_TEXT_SCRIPT = (GLYPH_INK_SCRIPT + File.read(File.join(__dir__, 'cut_text.js'))).freeze

      # Each drawn image, SVG and canvas in the view but the Framework's adaptive icon, its box cut to the screen.
      DRAWN_IMAGES_SCRIPT = <<~JS
        const screen = document.documentElement.getBoundingClientRect();
        const describe = (el) => el.tagName.toLowerCase() + (el.id ? '#' + el.id : '') +
          (el.classList.length ? '.' + [...el.classList].join('.') : '');
        return [...document.querySelectorAll('.view img, .view svg, .view canvas')]
          .filter((el) => !el.parentElement.closest('svg') && !el.matches('img.image--adaptive[data-adaptive]') &&
            el.checkVisibility({ opacityProperty: true }))
          .map((el) => {
            const box = el.getBoundingClientRect();
            const left = Math.max(box.left, 0);
            const top = Math.max(box.top, 0);
            const right = Math.min(box.right, screen.right);
            const bottom = Math.min(box.bottom, screen.bottom);
            return { name: describe(el), left, top, right, bottom, width: right - left, height: bottom - top };
          }).filter((image) => image.width >= 1 && image.height >= 1);
      JS

      HIDDEN_MARK = 'data-trmnlp-hidden'
      # The DOM with every element Firefox does not draw marked, so Capybara's visible text is what is on screen.
      DRAWN_DOM_SCRIPT = <<~JS.freeze
        const hidden = [...document.querySelectorAll('body *')]
          .filter((el) => !el.checkVisibility({ opacityProperty: true, visibilityProperty: true }));
        hidden.forEach((el) => el.setAttribute('#{HIDDEN_MARK}', ''));
        const copy = document.documentElement.cloneNode(true);
        hidden.forEach((el) => el.removeAttribute('#{HIDDEN_MARK}'));
        copy.querySelectorAll('script, style, noscript, template').forEach((el) => el.remove());
        return copy.outerHTML;
      JS

      attr_reader :html, :device, :view, :result, :wait_for, :wait_for_timeout, :asset_overrides
      attr_accessor :asset_swaps

      # rubocop:disable-next Metrics/ParameterLists -- what a render produced and how to wait for it
      def initialize(html:, device:, view:, browser:, result:, wait_for: nil, wait_for_timeout: 5,
                     asset_overrides: {})
        @html = html
        @wait_for = wait_for
        @wait_for_timeout = wait_for_timeout
        @device = device
        @view = view
        @browser = browser
        @result = result
        @asset_overrides = asset_overrides
        browser.load(self)
        super(Capybara.string(drawn_dom(browser.on(self) { it.execute_script(DRAWN_DOM_SCRIPT) })))
      end

      def box(selector)
        rect = evaluate("(() => { const el = document.querySelector(#{selector.to_json}); " \
                        'return el && el.getBoundingClientRect().toJSON(); })()')
        raise TestingError, "No element matches #{selector.inspect} on the #{view} view" unless rect

        Box.new(**rect.slice('left', 'top', 'right', 'bottom', 'width', 'height').transform_keys(&:to_sym))
      end

      # Where the view's layout is drawn; nil on a page without one.
      def layout_box = @layout_box ||= (box('.layout') if has_css?('.layout', wait: false))

      # Reads what the dark mode checks compare while the page is still open, so the next render does not load it again.
      def measure
        png_path
        layout_box
        drawn_images
        self
      end

      def evaluate(expression) = @browser.on(self) { it.execute_script("return (#{expression});") }

      def overflowing(except: nil) = @browser.on(self) { it.execute_script(OVERFLOW_SCRIPT, except) }

      def drawn_images
        @drawn_images ||= @browser.on(self) { it.execute_script(DRAWN_IMAGES_SCRIPT) }.map do |image|
          [image['name'], Box.new(**image.slice(*Box.members.map(&:to_s)).transform_keys(&:to_sym))]
        end
      end

      def cut_text = @browser.on(self) { it.execute_script(CUT_TEXT_SCRIPT) }

      def clamped_with_room = @browser.on(self) { it.execute_script(CLAMPED_WITH_ROOM_SCRIPT) }

      def overlapping_text
        @browser.on(self) do |driver|
          found = driver.execute_script(OVERLAPPING_TEXT_SCRIPT)
          TextInk.new(driver).overlapping(found['candidates']) + found['under_title_bar']
        end
      end

      def requests = result.requests

      # Script errors, unhandled rejections, console.error lines and files that failed to load.
      def problems = evaluate('window.__trmnlpProblems || []')

      # The screenshot, quantized for the device. It is taken the first time it is asked for, so a test that
      # only reads the page does not wait for a picture.
      def png_path = @png_path ||= @browser.capture(self)

      def png_bytes = File.binread(png_path)

      # The text of each QR code that scans in the PNG, so on what the device shows; within: a selector
      # limits the scan to that element.
      def qr_codes(within: nil) = QrScanner.new(png_path, area: within && box(within)).texts

      def drawn_dom(source)
        document = Nokogiri::HTML(source)
        document.css("[#{HIDDEN_MARK}]").each { it['hidden'] = 'hidden' }
        document.to_html
      end

      def inspect = "#<#{self.class.name} #{device.name} #{view}>"
    end
  end
end
