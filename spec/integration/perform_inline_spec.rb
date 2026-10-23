require 'spec_helper'
require 'sidekiq/test_api'

class InlineBatchWorker
  include Sidekiq::Worker

  class << self
    attr_accessor :performed
  end

  def perform
    self.class.performed << { bid: bid, batch_bid: batch&.bid }
  end
end

class InlineBatchCallback
  class << self
    attr_accessor :events
  end

  def on_complete(status, options)
    self.class.events << [:complete, status.bid]
  end

  def on_success(status, options)
    self.class.events << [:success, status.bid]
  end
end

describe 'Batch with perform_inline' do
  let(:batch) { Sidekiq::Batch.new }

  before do
    InlineBatchWorker.performed = []
    InlineBatchCallback.events = []

    # An inline job finishes before the jobs block returns, so the pending
    # count must be pushed immediately or the batch never sees it complete.
    Sidekiq.default_configuration[:batch_push_interval] = 0

    # perform_inline runs the default server chain; drain_all (used for the
    # callback jobs) runs the testing server chain.
    Sidekiq.default_configuration.server_middleware do |chain|
      chain.add Sidekiq::Batch::Middleware::ServerMiddleware
    end
    Sidekiq::Testing.server_middleware do |chain|
      chain.add Sidekiq::Batch::Middleware::ServerMiddleware
    end

    batch.on(:complete, InlineBatchCallback)
    batch.on(:success, InlineBatchCallback)

    Sidekiq::Testing.fake! do
      batch.jobs { InlineBatchWorker.perform_inline }
      Sidekiq::Worker.drain_all
    end
  end

  after do
    Sidekiq.default_configuration[:batch_push_interval] = nil
    Sidekiq.default_configuration.server_middleware.remove(Sidekiq::Batch::Middleware::ServerMiddleware)
    Sidekiq::Testing.server_middleware.remove(Sidekiq::Batch::Middleware::ServerMiddleware)
  end

  it 'exposes bid and batch to the job' do
    expect(InlineBatchWorker.performed).to eq([{ bid: batch.bid, batch_bid: batch.bid }])
  end

  it 'runs the complete and success callbacks' do
    expect(InlineBatchCallback.events).to eq([[:complete, batch.bid], [:success, batch.bid]])
  end

  it 'cleans up redis keys' do
    expect(Sidekiq.redis { |r| r.keys('BID-*') }).to eq([])
  end
end
