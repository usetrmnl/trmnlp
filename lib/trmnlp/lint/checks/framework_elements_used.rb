# frozen_string_literal: true

require_relative '../check'

module TRMNLP
  module Lint
    module Checks
      # Reports markup that draws all of its text with its own <style> block and no framework
      # element. Markup that draws no text, such as art made of images, passes.
      class FrameworkElementsUsed < Check
        MESSAGE = 'A <style> block draws all the text and no element uses title, value, label or description, ' \
                  'so the text keeps one size on every screen. Use the framework elements with lg: steps.'
        LEARN_MORE = 'https://trmnl.com/framework/docs/3.4/element_sizes'
        STYLE_BLOCK = /<style\b/i
        ELEMENT = /\A(?:title|value|label|description)(?:--|\z)/
        LIQUID_OR_SCRIPT = %r{\{\{.*?\}\}|\{%.*?%\}|<script\b[^>]*>.*?</script>}m
        SIZED_ELEMENT = /\A(?:title|value|label|description)--/
        SCRIPT_WRITES_TEXT = /\b(?:textContent|innerText|innerHTML|insertAdjacentHTML|fillText|document\.write)\b/

        private

        def pass? = source.html_fragments.values.none? { it.at_css('style') } || element_classes? || !draws_text?

        def draws_text? = source.html_fragments.values.any? { markup_text?(it) || script_text?(it) }

        def markup_text?(fragment)
          fragment.xpath('.//text()[not(ancestor::style or ancestor::script)]')
                  .any? { it.text.strip != '' && !in_title_bar?(it) }
        end

        def script_text?(fragment) = fragment.css('script').any? { it.text.match?(SCRIPT_WRITES_TEXT) }

        def element_classes? = used_classes.any? { element_class?(it, ELEMENT) } || sized_element_named?

        def element_class?(name, pattern) = name.split(':').last.to_s.match?(pattern)

        # A Liquid variable or a script can put the class on an element; a bare `title` there is often a variable.
        def sized_element_named?
          source.markup_files.values.flat_map { it.scan(LIQUID_OR_SCRIPT) }.flat_map { it.scan(/[\w:-]+/) }
                .any? { element_class?(it, SIZED_ELEMENT) }
        end

        # The title bar's title keeps the framework's size, so it says nothing about the rest of the text.
        def used_classes
          source.html_fragments.values.flat_map { it.css('[class]').reject { in_title_bar?(it) } }
                .flat_map { it['class'].split }
        end

        def in_title_bar?(node) = [node, *node.ancestors].any? { title_bar?(it) }

        def title_bar?(node) = node.element? && node['class'].to_s.split.include?('title_bar')
      end
    end
  end
end
