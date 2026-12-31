# frozen_string_literal: true

require 'json'

module TRMNLP
  # What `trmnlp test` and the live preview both report about a drawn page.
  module PageProblems
    # inkOf(box, glyph, style): the edges of a glyph's ink, for the scripts that look for text a box cuts.
    GLYPH_INK_SCRIPT = File.read(File.join(__dir__, 'testing/glyph_ink.js')).freeze
    # Text whose glyphs reach past a box that hides its overflow, past the screen, or below the title bar's top.
    CUT_TEXT_SCRIPT = (GLYPH_INK_SCRIPT + File.read(File.join(__dir__, 'testing/cut_text.js'))).freeze
    # What a page draws when its data or one of its templates is missing. JavaScript reads the source too.
    LEAKED_TEXT_PATTERN = Regexp.new(
      ['Missing template', 'Liquid (?:syntax )?error', 'Large payload received',
       '\bundefined\b', '\bNaN\b', '\bnull\b', '\[object Object\]', '\{\{', '\{%'].join('|')
    )

    # Tells the preview around the page, which cannot read the page itself.
    def self.report_script(transform_error) = <<~JS
      () => {
        const cutText = () => { #{CUT_TEXT_SCRIPT} };
        const leaked = document.body.innerText.match(new RegExp(#{LEAKED_TEXT_PATTERN.source.to_json}, 'g')) || [];
        const known = #{[transform_error&.then { "Transform failed: #{it}" }].compact.to_json.gsub('<', '\\u003c')};
        const problems = [...known, ...cutText(), ...[...new Set(leaked)].map((text) => `"${text}" is drawn on the screen`)];
        parent.postMessage({ trmnlpProblems: problems }, '*');
      }
    JS
  end
end
