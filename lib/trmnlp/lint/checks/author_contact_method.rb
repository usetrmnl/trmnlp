# frozen_string_literal: true

require_relative '../check'

module TRMNLP
  module Lint
    module Checks
      # Recipe review asks for a contact that is not Discord, because not every
      # user has access to Discord.
      class AuthorContactMethod < Check
        MESSAGE = 'Add an email address, web link or GitHub link to the author_bio custom field, ' \
                  'so users can reach you with questions or issues. A Discord link alone is not enough.'
        LEARN_MORE = 'https://help.trmnl.com/en/articles/10513740-custom-plugin-form-builder#h_02dd8f84a9'
        CONTACT_KEYS = %w[email_address github_url learn_more_url].freeze
        CONTACT_PATTERN = %r{[^\s@]+@[^\s@]+\.\w+|https?://\S+}
        LINK_HOST = %r{\Ahttps?://(?:www\.)?([^/"'<>\s]+)}

        private

        def pass?
          author_bio = source.custom_field_definitions.find { it['field_type'] == 'author_bio' }
          return false unless author_bio

          contacts(author_bio.values_at(*CONTACT_KEYS).join(' ')).any? ||
            contacts(author_bio['description']).any? { !data_source_link?(it) }
        end

        def contacts(text) = text.to_s.scan(CONTACT_PATTERN).grep_v(/discord/i)

        # A description often credits the API the plugin reads; that link reaches no one.
        def data_source_link?(contact)
          host = contact[LINK_HOST, 1]
          host && [source.settings['polling_url'], source.all_markup, source.transform_code].join(' ').include?(host)
        end
      end
    end
  end
end
