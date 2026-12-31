# frozen_string_literal: true

require 'date'
require 'json'
require 'yaml'

module TRMNLP
  # Saves custom fields to .trmnlp.yml and keeps the rest of the file, comments included, as the user wrote it.
  class CustomFieldsFile
    KEY = 'custom_fields'
    # The YAML parser counts these as the end of a line and String#lines does not, so its positions would be off.
    UNUSUAL_LINE_ENDS = /\r(?!\n)|[\u0085\u2028\u2029]/
    LOAD_OPTIONS = { permitted_classes: [Date, Time] }.freeze

    def initialize(path)
      @path = path
    end

    # A field with a nil value is removed.
    def save(changes)
      config = @path.exist? ? YAML.safe_load_file(@path, **LOAD_OPTIONS) || {} : {}
      before = config[KEY] || {}
      after = before.merge(changes).reject { |name, _| changes.key?(name) && changes[name].nil? }
      return if after.eql?(before)

      config[KEY] = after
      @path.binwrite(edit(changes, config) || YAML.dump(config))
    end

    private

    # nil when the edit would not give exactly the expected data, such as when the whole file is one {...}.
    def edit(changes, expected)
      text = @path.exist? ? @path.binread.force_encoding(Encoding::UTF_8) : ''
      return if text.match?(UNUSUAL_LINE_ENDS)

      edited = changes.reduce(text) { |current, (name, value)| Edit.new(current).call(name, value) }
      # Block text at the end of a file needs the newline that some files lack.
      [edited, edited + (text[/\r?\n/] || "\n")].find { YAML.safe_load(it, **LOAD_OPTIONS).eql?(expected) }
    rescue Psych::Exception
      nil
    end

    # Changes one field in the text, at the positions the YAML parser reports.
    class Edit
      BLOCK_TEXT = [Psych::Nodes::Scalar::LITERAL, Psych::Nodes::Scalar::FOLDED].freeze

      def initialize(text)
        @text = text
        @newline = text[/\r?\n/] || "\n"
        @line_starts = text.lines.reduce([0]) { |starts, line| starts << (starts.last + line.length) }
        root = YAML.parse_stream(text).children.first&.root
        @custom_fields = find_entry(root, KEY) if root&.mapping?
      end

      def call(name, value)
        return (value.nil? ? @text : append_custom_fields(name, value)) unless @custom_fields

        fields = @custom_fields.last
        return replace_all(fields.to_ruby || {}, name, value) unless block_collection?(fields)

        entry = find_entry(fields, name)
        return (entry ? remove(entry) : @text) if value.nil?

        entry ? replace_value(entry, value) : add(name, value)
      end

      protected

      def empty_custom_fields = replace_value(@custom_fields, {})

      private

      def find_entry(mapping, name) = mapping.children.each_slice(2).find { |key, _| key.to_ruby == name }

      def append_custom_fields(name, value)
        start = @text.empty? || @text.end_with?("\n") ? @text : @text + @newline
        start + entry_lines(KEY, { name => value }).map { it + @newline }.join
      end

      # For custom_fields that are empty or on one line, such as {name: Bluey}.
      def replace_all(fields, name, value)
        replace_value(@custom_fields, value.nil? ? fields.except(name) : fields.merge(name => value))
      end

      def add(name, value)
        fields = @custom_fields.last
        column = fields.children.first.start_column
        # Past a comment that belongs to the last field, such as a commented-out list item.
        position = @text.match(/\G(?:\r?\n {#{column + 1},}#[^\r\n]*)*/, line_end(end_of(fields))).end(0)
        splice(position, position, ['', *indent(entry_lines(name, value), column)])
      end

      def remove((key, value))
        text = splice(@line_starts[key.start_line], line_end(end_of(value)) + @newline.length, [])
        # custom_fields with nothing after it is nil, which the config does not accept.
        @custom_fields.last.children.size == 2 ? Edit.new(text).empty_custom_fields : text
      end

      def replace_value((key, old), value)
        first, *rest = entry_lines('', value)
        first = first.delete_prefix("'':").lstrip
        list = value.is_a?(Array) && old.is_a?(Psych::Nodes::Sequence) && block_collection?(old)
        splice(offset(key.end_line, key.end_column), line_end(end_of(old)),
               [before_value(key, old, first) + first + after_value(key, old),
                *indent(rest, (list ? old : key).start_column)])
      end

      # The colon, with the spaces the user put after it.
      def before_value(key, old, first)
        between = @text[offset(key.end_line, key.end_column)...start_of(old)]
        return ':' if first.empty?

        between.match?(/\A\s*:[ \t]+\z/) ? between : ': '
      end

      # The comment on the line of the value, and the ones between a key and the first item of its list.
      def after_value(key, old)
        return @text[end_of(old)...line_end(end_of(old))] unless block_collection?(old) || block_text?(old)
        return @text[start_of(old)...line_end(start_of(old))].sub(/\A[|>][-+\d]*/, '') if block_text?(old)

        after_colon = @text.index(':', offset(key.end_line, key.end_column)) + 1
        @text[after_colon...@line_starts[old.start_line]].chomp
      end

      # YAML in block style, one string per line. Text that ends in empty lines goes in quotes, because
      # in block style the lines after it in the file would become part of it.
      def entry_lines(name, value)
        key = YAML.dump({ name => nil }).lines[1].rstrip
        return [key, *indent(value.flat_map { |entry| entry_lines(*entry) }, 2)] if value.is_a?(Hash) && value.any?

        lines = YAML.dump({ name => value }, line_width: -1).lines(chomp: true).drop(1)
        lines.grep(/\|\d*\+\z/).empty? ? lines : ["#{key} #{value.to_json}"]
      end

      def indent(lines, column) = lines.map { it.empty? ? it : (' ' * column) + it }

      def splice(from, to, lines) = "#{@text[...from]}#{lines.join(@newline)}#{@text[to..]}"

      def offset(line, column) = @line_starts.fetch(line) { @text.length } + column

      def start_of(node) = offset(node.start_line, node.start_column)

      # The parser ends a list at the next key, and block text after the empty lines below it.
      def end_of(node)
        return end_of(node.children.last) if block_collection?(node)

        position = offset(node.end_line, node.end_column)
        return position unless block_text?(node)

        keeps_empty_lines = @text[start_of(node)..].match?(/\A[|>]\d*\+/)
        @text[...position].sub(keeps_empty_lines ? /\r?\n\z/ : /(\r?\n[ \t]*)+\z/, '').length
      end

      def line_end(position) = @text.index(/\r?\n|\z/, position)

      def block_collection?(node) = !node.scalar? && node.style == Psych::Nodes::Mapping::BLOCK

      def block_text?(node) = node.scalar? && BLOCK_TEXT.include?(node.style)
    end
  end
end
