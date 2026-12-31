# frozen_string_literal: true

require 'mini_magick'

module TRMNLP
  module Testing
    # How many pixels of a PNG stand out from its background, the gray level most pixels have; area: a box
    # counts only inside it.
    class InkCount
      # Half the gray scale: text and lines pass; a faint tint or frame does not, on white or on black.
      MIN_DIFFERENCE = 128

      def initialize(path, area: nil)
        @path = path
        @area = area
      end

      def pixels
        levels = gray_levels.tally
        background = levels.max_by { |level, count| [count, -level] }.first
        levels.sum { |level, count| (level - background).abs > MIN_DIFFERENCE ? count : 0 }
      end

      private

      # The gray level, 0-255, of each pixel. Read from the block, as `call` answers without a last newline byte.
      def gray_levels
        convert = MiniMagick.convert
        convert << @path
        convert << '-crop' << crop_geometry << '+repage' if @area
        convert << '-colorspace' << 'gray' << '-depth' << '8' << 'gray:-'
        convert.call { |stdout, *| return stdout.bytes }
      end

      def crop_geometry = "#{@area.width.round}x#{@area.height.round}+#{@area.left.round}+#{@area.top.round}"
    end
  end
end
