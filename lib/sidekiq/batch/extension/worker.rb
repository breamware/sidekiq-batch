module Sidekiq::Batch::Extension
  module Worker
    # Allow setting bid and batch directly on worker instances
    # This enables compatibility with Sidekiq's perform_sync and perform_inline methods
    attr_writer :bid, :batch

    # Check current execution context first,
    # then fall back to instance variable (for sync execution without middleware)
    def bid
      Thread.current[:batch]&.bid || (defined?(@bid) ? @bid : nil)
    end

    # Check current execution context first,
    # then fall back to instance variable (for sync execution without middleware)
    def batch
      Thread.current[:batch] || (defined?(@batch) ? @batch : nil)
    end

    def valid_within_batch?
      batch&.valid?
    end
  end
end
