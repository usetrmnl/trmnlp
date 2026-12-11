# frozen_string_literal: true

require_relative '../check'

module TRMNLP
  module Lint
    module Checks
      # Reports custom_field_values (no "s" on fields): TRMNL has no such variable, so it is always empty.
      class CustomFieldsValuesSpelled < Check
        MESSAGE = 'The markup or transform reads custom_field_values, which is always empty. ' \
                  'The custom field values are in trmnl.plugin_settings.custom_fields_values.'
        PATTERN = /\bcustom_field_values\b/

        private

        def pass? = !source.all_markup.match?(PATTERN) && !source.transform_code.match?(PATTERN)
      end
    end
  end
end
