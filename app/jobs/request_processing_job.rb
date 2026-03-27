class RequestProcessingJob < ApplicationJob
  queue_as :default

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 5

  discard_on ActiveJob::DeserializationError

  def perform(processing_request_id)
    processing_request = ProcessingRequest.find(processing_request_id)
    ProcessingRequests::Runner.new(processing_request).call
  end
end
