# frozen_string_literal: true

require 'yaml'

require_relative '../select_field_choices'

module TRMNLP
  module Testing
    # The screens a recipe is drawn on: TRMNL's own devices, in landscape and portrait.
    PUBLISHABLE_RECIPE_SCREENS = [
      { device: 'og_png' }, { device: 'og_plus' }, { device: 'og_plus', orientation: :portrait },
      { device: 'v2' }, { device: 'v2', orientation: :portrait }
    ].freeze
    PUBLISHABLE_RECIPE_VIEWS = %w[full half_horizontal half_vertical quadrant].freeze
    PUBLISHABLE_RECIPE_API_FAILURES = {
      'answers with nothing' => { json: {} }, 'answers 500' => { status: 500, body: '' },
      'cannot be reached' => { error: :reset }
    }.freeze
    # A field with more options than this is drawn with its first and last.
    PUBLISHABLE_RECIPE_MAX_OPTIONS = 20
    # Share of a layout's ink its dark mode render must keep. Of 17 recipes measured on 10-13, those that draw
    # well in dark mode kept 85% or more; those whose text turned black on black kept 0% to 15%.
    DARK_MODE_MIN_INK_KEPT = 0.5
    DARK_MODE_MIN_LIGHT_IMAGE_INK_PIXELS = 16
    # Share of an image's ink its dark mode render must keep: lost icons kept 0%, the lowest one shown 17% (10-14).
    DARK_MODE_MIN_IMAGE_INK_KEPT = 0.05

    # Each select and boolean field's keyname and the values it can save, from the plugin's settings.yml.
    def self.option_field_values
      path = File.join(plugin_dir, 'src', 'settings.yml')
      fields = File.exist?(path) ? Array(YAML.safe_load_file(path, aliases: true)&.dig('custom_fields')) : []
      fields.select { %w[select boolean].include?(it['field_type']) }.to_h do |field|
        # TRMNL saves a boolean field as the string "true" or "false".
        values = if field['field_type'] == 'boolean' then %w[true false]
                 else SelectFieldChoices.new(field).pairs.map { it.last.to_s }
                 end
        [field['keyname'], values.size > PUBLISHABLE_RECIPE_MAX_OPTIONS ? values.values_at(0, -1) : values]
      end
    end

    def self.screen_name(screen)
      device = screen[:device].is_a?(Hash) ? screen[:device][:model] : screen[:device]
      [device, screen[:orientation], screen[:palette], ('dark mode' if screen[:dark_mode])].compact.join(' ')
    end
  end
end

# rubocop:disable-next Metrics/BlockLength -- one shared group, one check per example
RSpec.shared_examples 'a publishable recipe' do |screens: TRMNLP::Testing::PUBLISHABLE_RECIPE_SCREENS,
                                                 dark_mode_screen: { device: 'v2' }, option_screens: screens.first(1)|
  let(:recipe_inputs) do
    { mocks: respond_to?(:mocks) ? mocks : {}, custom_fields: respond_to?(:custom_fields) ? custom_fields : {},
      variables: respond_to?(:variables) ? variables : {}, now: respond_to?(:now) ? now : nil,
      data: respond_to?(:data) ? data : nil }
  end

  def draw_cleanly
    have_no_problems.and(have_no_leaked_text).and(have_ink)
                    .and(have_no_text_clamped_with_room_to_spare).and(have_no_overlapping_text).and(have_no_cut_text)
  end

  TRMNLP::Testing::PUBLISHABLE_RECIPE_VIEWS.product(screens).each do |view, screen|
    it "draws the #{view} view on #{TRMNLP::Testing.screen_name(screen)} without page errors" do
      expect(trmnl.render(view:, **screen, **recipe_inputs)).to draw_cleanly
    end
  end

  TRMNLP::Testing::PUBLISHABLE_RECIPE_VIEWS.each do |view|
    it "keeps the #{view} view's content in dark mode" do
      light = trmnl.render(view:, **dark_mode_screen, **recipe_inputs).measure
      expect(trmnl.render(view:, **dark_mode_screen, **recipe_inputs, dark_mode: true))
        .to keep_the_content_of(light).and keep_each_image_of(light)
    end
  end

  TRMNLP::Testing::PUBLISHABLE_RECIPE_API_FAILURES.each do |failure, answer|
    it "draws the full view when the API #{failure}" do
      screen = trmnl.render(**screens.first, **recipe_inputs, mocks: { '*' => answer })
      expect(screen).to have_no_problems.and(have_no_leaked_text).and(have_no_transform_error)
    end
  end

  TRMNLP::Testing.option_field_values.each do |keyname, values|
    option_screens.product(values).each do |screen, value|
      it "draws the full view on #{TRMNLP::Testing.screen_name(screen)} with #{keyname} set to #{value}" do
        custom_fields = recipe_inputs[:custom_fields].merge(keyname => value)
        expect(trmnl.render(**screen, **recipe_inputs, custom_fields:))
          .to draw_cleanly.and(have_no_transform_error).and(have_a_mock_for_every_request)
      end
    end
  end

  it 'has a mock for every request it makes' do
    expect(trmnl.transform(device: screens.first[:device], **recipe_inputs)).to have_a_mock_for_every_request
  end

  it 'runs its transform without error' do
    expect(trmnl.transform(device: screens.first[:device], **recipe_inputs).error).to be_nil
  end

  it "stays within TRMNL's serverless limits" do
    expect(trmnl.transform(device: screens.first[:device], **recipe_inputs)).to stay_within_serverless_limits
  end
end
