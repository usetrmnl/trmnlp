# frozen_string_literal: true

module TRMNLP
  module Lint
    # Adds reporting metadata without changing a check's existing #issues API.
    # Rule IDs are the snake_case check names and are part of the report contract.
    class Diagnostic
      SETTINGS_KEYS = {
        'title_casing' => 'name', 'title_length' => 'name',
        'description_length' => 'description', 'recipe_overview_length' => 'recipe_overview',
        'webhook_url_shown' => 'strategy'
      }.freeze
      MARKUP_PATTERNS = {
        'no_async_functions' => /async function/i,
        'no_opacity' => Checks::NoOpacity::PATTERN,
        'custom_fields_values_spelled' => Checks::CustomFieldsValuesSpelled::PATTERN,
        'no_size_classes' => Checks::NoSizeClasses::PATTERN,
        'no_external_qr_codes' => Checks::NoExternalQrCodes::PATTERN,
        'waits_for_dom_load' => Regexp.new(Regexp.union(Checks::WaitsForDomLoad::FORBIDDEN).source, Regexp::IGNORECASE),
        'limited_inline_styles' => /\sstyle\s*=/i,
        'framework_elements_used' => Checks::FrameworkElementsUsed::STYLE_BLOCK,
        'highcharts_animations_disabled' => /highcharts/i,
        'highcharts_elements_unique' => /highcharts/i
      }.freeze

      def initialize(check, source, finding)
        @check = check
        @source = source
        @finding = finding
      end

      def to_h
        finding.merge(rule_id:, severity: 'error', locations: locations.uniq)
      end

      private

      attr_reader :check, :source, :finding

      def rule_id = Lint.rule_id(check.class)

      # rubocop:disable-next Metrics/CyclomaticComplexity -- one branch per rule that locates its own findings
      def locations
        return source.yaml_location('src/settings.yml', SETTINGS_KEYS[rule_id]) if SETTINGS_KEYS.key?(rule_id)
        return source.locations(MARKUP_PATTERNS[rule_id]) if MARKUP_PATTERNS.key?(rule_id)

        case rule_id
        when 'arbitrary_values_in_range', 'no_negative_spacing', 'framework_classes_exist', 'framework_prefixes_exist'
          class_locations
        when 'layouts_have_content' then empty_view_locations
        when 'form_fields_valid' then form_field_locations
        when 'custom_field_links_embedded' then custom_field_description_locations
        when 'custom_fields_used' then project_field_locations
        when 'no_refresh_rate_field' then settings_field_locations
        when 'no_custom_filters', 'no_unknown_filters' then filter_locations
        when 'title_bar_outside_layout', 'no_nested_layouts'
          check.misplaced_elements.map { |path, element| source.element_location(path, element) }
        when 'gray_text_has_one_bit_class' then gray_text_locations
        when 'image_links_reachable' then source.locations(Regexp.union(check.unreachable_urls))
        when 'select_options_split_label_and_value' then split_option_locations
        when 'no_style_restyling_framework' then style_block_locations
        else []
        end
      end

      def class_locations
        css_class = finding[:message][/\A'([^']+)'/, 1]
        # Up to the end of the class, so `lg:title` does not also find `lg:title--small`.
        css_class ? source.locations(Regexp.new("#{Regexp.escape(css_class)}(?![\\w-])")) : []
      end

      def filter_locations
        source.locations(Checks::NoCustomFilters.usage_pattern(finding[:message][/Filter '([^']+)'/, 1]))
      end

      def empty_view_locations
        return [] if source.shared_markup.length >= Checks::LayoutsHaveContent::MIN_CONTENT_LENGTH

        source.view_markup.filter_map do |view, markup|
          if markup.length < Checks::LayoutsHaveContent::MIN_CONTENT_LENGTH
            { path: "src/#{view}.liquid", line: 1, column: 1, snippet: markup }
          end
        end
      end

      def split_option_locations
        check.split_options.flat_map do |field, option|
          source.yaml_location('src/settings.yml', 'custom_fields', field, 'options', option)
        end
      end

      def gray_text_locations
        classes = finding[:message][/\A'([^']+)'/, 1]
        check.offending_elements.select { |_, element| Checks::GrayTextHasOneBitClass.class_list(element) == classes }
             .map { |path, element| source.element_location(path, element) }
      end

      def style_block_locations
        kind = Checks::NoStyleRestylingFramework::KINDS.find { |_, (message, _)| message == finding[:message] }&.first
        check.occurrences.fetch(kind, []).map { |path, offset| source.offset_location(path, offset) }
      end

      def settings_field_locations
        keyname = finding[:message][/Form field '([^']+)'/, 1]
        index = source.custom_field_definitions.index { it['keyname'].to_s == keyname }
        index ? source.yaml_location('src/settings.yml', 'custom_fields', index) : []
      end

      def form_field_locations
        warning = finding[:message].split(' — ', 2).last
        source.custom_field_definitions.each_with_index.flat_map do |field, index|
          if FormField.validate(field).include?(warning)
            source.yaml_location('src/settings.yml', 'custom_fields', index)
          else
            []
          end
        end
      end

      def custom_field_description_locations
        keyname, key = finding[:message].match(/\ACustom field '([^']*)' (\S+) has/)&.captures
        index = source.custom_field_definitions.index { it['keyname'].to_s == keyname }
        index ? source.yaml_location('src/settings.yml', 'custom_fields', index, key) : []
      end

      def project_field_locations
        key = finding[:message][/Custom field '([^']+)'/, 1]
        return [] unless key

        # Project custom-field values can contain credentials. Show the key,
        # but never echo its value into terminal output or CI artifacts.
        source.yaml_location('.trmnlp.yml', 'custom_fields', key).map do |location|
          location.merge(snippet: "#{key}: [value omitted]")
        end
      end
    end
  end
end
