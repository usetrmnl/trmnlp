# frozen_string_literal: true

require 'spec_helper'
require 'trmnlp/draw_data'

RSpec.describe TRMNLP::DrawData do
  subject(:draw_data) { described_class.new(assembler) }

  let(:assembler) { instance_double(TRMNLP::UserDataAssembler) }
  let(:runs) { Queue.new }

  before do
    allow(assembler).to receive(:call) do |device:|
      runs << device
      sleep 0.02
      { 'items' => ['one'] }
    end
  end

  it 'runs once for layouts of one device drawn at the same time' do
    draw_data.start('1')
    Array.new(4) { Thread.new { draw_data.call(device: { 'model' => 'v2' }) } }.each(&:join)
    expect(runs.size).to eq(1)
  end

  it 'runs again for another device' do
    draw_data.start('1')
    %w[v2 og_png].each { draw_data.call(device: { 'model' => it }) }
    expect(runs.size).to eq(2)
  end

  { 'the next draw' => %w[1 2], 'a request that names no draw' => [nil, nil] }.each do |name, draws|
    it "runs again for #{name}" do
      draws.each do |draw|
        draw_data.start(draw)
        draw_data.call
      end
      expect(runs.size).to eq(2)
    end
  end

  it 'gives each layout its own copy' do
    draw_data.start('1')
    draw_data.call['items'] << 'two'
    expect(draw_data.call).to eq('items' => ['one'])
  end

  context 'when the transform fails on one device' do
    before do
      allow(assembler).to receive(:call) do |device:, &on_failure|
        on_failure.call('KeyError: nope') if device['model'] == 'og_png'
        {}
      end
    end

    it 'keeps the error with that device, whatever ran after it' do
      errors = %w[og_png v2].map { draw_data.transform_error(device: { 'model' => it }) }
      expect(errors).to eq(['KeyError: nope', nil])
    end
  end

  it 'raises what the run raised' do
    allow(assembler).to receive(:call).and_raise(TRMNLP::RenderError, 'no data')
    expect { draw_data.call }.to raise_error(TRMNLP::RenderError, 'no data')
  end
end
