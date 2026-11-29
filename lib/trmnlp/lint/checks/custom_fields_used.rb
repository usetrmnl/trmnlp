# frozen_string_literal: true

require_relative '../check'

module TRMNLP
  module Lint
    module Checks
      # Reports custom fields declared in .trmnlp.yml that never appear in the
      # polling settings, the markup or the serverless transform — one finding
      # per unused field.
      class CustomFieldsUsed < Check
        SETTINGS_KEYS = %w[polling_url polling_headers polling_body].freeze

        def issues
          source.custom_field_values.keys.reject { |keyname| used?(keyname) }.map do |keyname|
            { message: "Custom field '#{keyname}' is not used in form fields, markup or the transform." }
          end
        end

        private

        def used?(keyname)
          pattern = /#{Regexp.escape(keyname)}/
          searchable_text.match?(pattern) || built_name_prefixes.any? { keyname.start_with?(it) }
        end

        def searchable_text
          @searchable_text ||= [searchable_settings, source.all_markup, source.transform_code].join(' ')
        end

        # `line_{{ n }}` in Liquid or `email_${n}` in JavaScript builds the names of fields that start with it.
        def built_name_prefixes = @built_name_prefixes ||= searchable_text.scan(/(\w+_)(?:\{\{|\$\{)/).flatten.uniq

        def searchable_settings
          @searchable_settings ||= SETTINGS_KEYS.filter_map { |key| source.settings[key] }.join(' ')
        end
      end
    end
  end
end
