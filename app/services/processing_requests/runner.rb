module ProcessingRequests
  class Runner
    def initialize(processing_request, gateway: DownstreamGateway.new, logger: Rails.logger)
      @processing_request = processing_request
      @gateway = gateway
      @logger = logger
    end

    def call
      with_request_logging do
        return skip("request already finished") unless start_processing

        result = @gateway.call(@processing_request)
        finish_successfully(result)
      rescue DownstreamGateway::RetryableError => error
        handle_retryable_failure(error)
      rescue DownstreamGateway::PermanentError => error
        handle_permanent_failure(error)
      rescue StandardError => error
        handle_unexpected_failure(error)
        raise
      end
    end

    private

    def start_processing
      @processing_request.reload

      @processing_request.with_lock do
        return false if @processing_request.terminal?

        if @processing_request.cancellation_requested?
          cancel_now
          return false
        end

        return false if @processing_request.processing?

        @processing_request.update!(
          status: "processing",
          processing_started_at: Time.current,
          attempts_count: @processing_request.attempts_count + 1,
          last_error_code: nil,
          last_error_class: nil,
          last_error_message: nil
        )
      end

      true
    end

    def finish_successfully(result)
      @processing_request.with_lock do
        if @processing_request.cancellation_requested?
          cancel_now(result_payload: result)
        else
          @processing_request.update!(
            status: "succeeded",
            result_payload: result,
            completed_at: Time.current
          )
        end
      end
    end

    def handle_retryable_failure(error)
      @processing_request.reload

      @processing_request.with_lock do
        if @processing_request.cancellation_requested?
          cancel_now
        elsif @processing_request.attempts_count >= ProcessingRequest::MAX_ATTEMPTS
          mark_failed(error, code: error.code, retryable: false)
        else
          @processing_request.update!(
            status: "queued",
            last_error_code: error.code,
            last_error_class: error.class.name,
            last_error_message: error.message
          )
          RequestProcessingJob.set(wait: retry_delay).perform_later(@processing_request.id)
        end
      end
    end

    def handle_permanent_failure(error)
      @processing_request.reload
      @processing_request.with_lock { mark_failed(error, code: error.code, retryable: false) }
    end

    def handle_unexpected_failure(error)
      @processing_request.reload

      @processing_request.with_lock do
        if @processing_request.attempts_count >= ProcessingRequest::MAX_ATTEMPTS
          mark_failed(error, code: "unexpected_error", retryable: false)
        else
          @processing_request.update!(
            status: "queued",
            last_error_code: "unexpected_error",
            last_error_class: error.class.name,
            last_error_message: error.message
          )
          RequestProcessingJob.set(wait: retry_delay).perform_later(@processing_request.id)
        end
      end
    end

    def mark_failed(error, code:, retryable:)
      @processing_request.update!(
        status: "failed",
        failed_at: Time.current,
        completed_at: Time.current,
        last_error_code: code,
        last_error_class: error.class.name,
        last_error_message: error.message,
        result_payload: { retryable: retryable, error: error.message, code: code }
      )
    end

    def cancel_now(result_payload: nil)
      @processing_request.update!(
        status: "canceled",
        canceled_at: Time.current,
        completed_at: Time.current,
        result_payload: result_payload || @processing_request.result_payload
      )
    end

    def retry_delay
      @processing_request.attempts_count.seconds
    end

    def skip(message)
      @logger.info("processing_request.skip #{message}")
    end

    def with_request_logging
      @logger.tagged("processing_request_id=#{@processing_request.id}", "idempotency_key=#{@processing_request.idempotency_key}") do
        yield
      end
    end
  end
end
