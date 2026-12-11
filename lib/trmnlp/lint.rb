# frozen_string_literal: true

require_relative 'lint/check'
require_relative 'lint/source'
require_relative 'lint/checks/title_casing'
require_relative 'lint/checks/title_length'
require_relative 'lint/checks/description_length'
require_relative 'lint/checks/recipe_overview_length'
require_relative 'lint/checks/layouts_have_content'
require_relative 'lint/checks/no_async_functions'
require_relative 'lint/checks/waits_for_dom_load'
require_relative 'lint/checks/limited_inline_styles'
require_relative 'lint/checks/no_style_restyling_framework'
require_relative 'lint/checks/framework_elements_used'
require_relative 'lint/checks/no_size_classes'
require_relative 'lint/checks/arbitrary_values_in_range'
require_relative 'lint/checks/no_negative_spacing'
require_relative 'lint/checks/no_opacity'
require_relative 'lint/checks/gray_text_has_one_bit_class'
require_relative 'lint/checks/highcharts_animations_disabled'
require_relative 'lint/checks/highcharts_elements_unique'
require_relative 'lint/checks/image_links_reachable'
require_relative 'lint/checks/custom_fields_used'
require_relative 'lint/checks/custom_fields_values_spelled'
require_relative 'lint/checks/form_fields_valid'
require_relative 'lint/checks/yes_no_selects_are_boolean'
require_relative 'lint/checks/select_options_split_label_and_value'
require_relative 'lint/checks/no_refresh_rate_field'
require_relative 'lint/checks/coordinates_use_lat_lon'
require_relative 'lint/checks/no_custom_filters'
require_relative 'lint/checks/no_unknown_filters'
require_relative 'lint/checks/author_contact_method'
require_relative 'lint/checks/title_bar_outside_layout'
require_relative 'lint/checks/no_nested_layouts'
require_relative 'lint/checks/framework_classes_exist'
require_relative 'lint/checks/framework_prefixes_exist'
require_relative 'lint/checks/no_external_qr_codes'
require_relative 'lint/checks/custom_field_links_embedded'
require_relative 'lint/checks/files_under_upload_limit'
require_relative 'lint/checks/webhook_url_shown'

module TRMNLP
  # Markup best-practice checks behind `trmnlp lint`.
  module Lint
    # Every check the lint command runs, in report order.
    CHECKS = [
      Checks::TitleCasing,
      Checks::TitleLength,
      Checks::DescriptionLength,
      Checks::RecipeOverviewLength,
      Checks::LayoutsHaveContent,
      Checks::NoAsyncFunctions,
      Checks::WaitsForDomLoad,
      Checks::LimitedInlineStyles,
      Checks::NoStyleRestylingFramework,
      Checks::FrameworkElementsUsed,
      Checks::NoSizeClasses,
      Checks::ArbitraryValuesInRange,
      Checks::NoNegativeSpacing,
      Checks::NoOpacity,
      Checks::GrayTextHasOneBitClass,
      Checks::HighchartsAnimationsDisabled,
      Checks::HighchartsElementsUnique,
      Checks::ImageLinksReachable,
      Checks::CustomFieldsUsed,
      Checks::CustomFieldsValuesSpelled,
      Checks::FormFieldsValid,
      Checks::YesNoSelectsAreBoolean,
      Checks::SelectOptionsSplitLabelAndValue,
      Checks::NoRefreshRateField,
      Checks::CoordinatesUseLatLon,
      Checks::NoCustomFilters,
      Checks::NoUnknownFilters,
      Checks::AuthorContactMethod,
      Checks::TitleBarOutsideLayout,
      Checks::NoNestedLayouts,
      Checks::FrameworkClassesExist,
      Checks::FrameworkPrefixesExist,
      Checks::NoExternalQrCodes,
      Checks::CustomFieldLinksEmbedded,
      Checks::FilesUnderUploadLimit,
      Checks::WebhookUrlShown
    ].freeze

    def self.rule_id(check_type) = check_type.name.split('::').last.gsub(/([a-z\d])([A-Z])/, '\1_\2').downcase
  end
end
