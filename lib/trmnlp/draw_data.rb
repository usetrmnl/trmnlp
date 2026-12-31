# frozen_string_literal: true

require 'active_support'
require 'active_support/core_ext/object/deep_dup'
require 'concurrent'
require 'delegate'

module TRMNLP
  # The data of one draw of the preview: its layouts share one transform run per device, as one TRMNL refresh does.
  class DrawData < SimpleDelegator
    def initialize(user_data_assembler)
      super
      @lock = Mutex.new
      @runs = Concurrent::Map.new
    end

    # A request that names no draw always gets fresh data.
    def start(draw)
      @lock.synchronize do
        @runs = Concurrent::Map.new if draw.nil? || draw != @draw
        @draw = draw
      end
    end

    def call(device: {})
      run = @runs.compute_if_absent(device) { Concurrent::Delay.new { __getobj__.call(device:) } }
      run.value!.deep_dup
    end
  end
end
