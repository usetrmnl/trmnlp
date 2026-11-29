# frozen_string_literal: true

require 'spec_helper'
require 'trmnlp/lint/source'
require 'trmnlp/lint/checks/custom_fields_values_spelled'

RSpec.describe TRMNLP::Lint::Checks::CustomFieldsValuesSpelled do
  subject(:check) { described_class.new(source) }

  let(:source) { instance_double(TRMNLP::Lint::Source, all_markup: markup, transform_code: transform) }
  let(:markup) { '' }
  let(:transform) { '' }

  describe '#issues' do
    context 'when the markup reads custom_field_values' do
      let(:markup) { '{% if trmnl.plugin_settings.custom_field_values.show_meta == "true" %}x{% endif %}' }

      it 'reports the issue' do
        expect(check.issues).not_to be_empty
      end
    end

    context 'when the transform reads custom_field_values' do
      let(:transform) { 'const show = input.trmnl.plugin_settings.custom_field_values.show_meta;' }

      it 'reports the issue' do
        expect(check.issues).not_to be_empty
      end
    end

    context 'when the markup reads custom_fields_values' do
      let(:markup) { '{{ trmnl.plugin_settings.custom_fields_values.show_meta }}' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end
  end
end
