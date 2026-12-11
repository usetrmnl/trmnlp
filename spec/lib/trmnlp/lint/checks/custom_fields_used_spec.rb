# frozen_string_literal: true

require 'spec_helper'
require 'trmnlp/lint/source'
require 'trmnlp/lint/checks/custom_fields_used'

RSpec.describe TRMNLP::Lint::Checks::CustomFieldsUsed do
  subject(:check) { described_class.new(source) }

  let(:source) do
    instance_double(TRMNLP::Lint::Source, custom_field_values: field_values, settings: {}, all_markup: markup,
                                          transform_code: transform)
  end

  let(:transform) { '' }

  describe '#issues' do
    context 'when a custom field never appears in the markup or settings' do
      let(:field_values) { { 'ghost' => 'value' } }
      let(:markup) { '<p>unrelated content</p>' }

      it 'reports the unused field' do
        expect(check.issues).not_to be_empty
      end
    end

    context 'when a custom field is read only by the serverless transform' do
      let(:field_values) { { 'epc_iban' => 'value' } }
      let(:markup) { '<p>{{ qr.payload }}</p>' }
      let(:transform) { 'const iban = input.trmnl.plugin_settings.custom_fields_values.epc_iban;' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when a custom field appears in neither the markup nor the transform' do
      let(:field_values) { { 'ghost' => 'value' } }
      let(:markup) { '<p>{{ qr.payload }}</p>' }
      let(:transform) { 'function run(input) { return {}; }' }

      it 'names the transform in the message' do
        expect(check.issues.first[:message]).to include('transform')
      end
    end

    context 'when the markup builds the name with Liquid' do
      let(:field_values) { { 'line_2' => 'value' } }
      let(:markup) { '{% for n in (1..4) %}{% capture key %}line_{{ n }}{% endcapture %}{{ cfv[key] }}{% endfor %}' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when the transform builds the name in a template string' do
      let(:field_values) { { 'email_3' => 'value' } }
      let(:markup) { '<p>{{ packages }}</p>' }
      let(:transform) { 'const email = settings[`email_${n}`];' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end

    context 'when a custom field is referenced in the markup' do
      let(:field_values) { { 'headline' => 'value' } }
      let(:markup) { '<p>{{ headline }}</p>' }

      it 'passes' do
        expect(check.issues).to be_empty
      end
    end
  end
end
