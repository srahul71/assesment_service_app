class DownstreamGateway
  class RetryableError < StandardError
    attr_reader :code

    def initialize(message = "Retryable downstream error", code: "downstream_retryable_error")
      super(message)
      @code = code
    end
  end

  class PermanentError < StandardError
    attr_reader :code

    def initialize(message = "Permanent downstream error", code: "downstream_permanent_error")
      super(message)
      @code = code
    end
  end

  def call(processing_request)
    simulate_latency(processing_request.payload["processing_time_ms"])
    behavior = processing_request.payload["simulation"] || "success"

    case behavior
    when "success", "slow_success"
      persist_receipt(processing_request)
    when "transient_failure"
      raise RetryableError.new("Transient downstream failure", code: "transient_failure")
    when "transient_failure_after_side_effect"
      return persisted_result(processing_request) if processing_request.downstream_receipt.present?

      persist_receipt(processing_request)
      raise RetryableError.new("Failure after downstream side effect", code: "post_side_effect_failure")
    when "permanent_failure"
      raise PermanentError.new("Permanent downstream rejection", code: "permanent_failure")
    else
      raise PermanentError.new("Unsupported simulation '#{behavior}'", code: "unsupported_simulation")
    end
  end

  private

  def persist_receipt(processing_request)
    receipt = DownstreamReceipt.find_or_create_by!(processing_request: processing_request) do |record|
      record.external_reference = "ext_#{processing_request.idempotency_key}"
      record.response_payload = {
        accepted_at: Time.current.iso8601,
        echoed_payload: processing_request.payload.except("processing_time_ms")
      }
    end

    {
      external_reference: receipt.external_reference,
      downstream_response: receipt.response_payload
    }
  end

  def persisted_result(processing_request)
    receipt = processing_request.downstream_receipt || DownstreamReceipt.find_by!(processing_request: processing_request)

    {
      external_reference: receipt.external_reference,
      downstream_response: receipt.response_payload
    }
  end

  def simulate_latency(processing_time_ms)
    return unless processing_time_ms.present?

    sleep([processing_time_ms.to_i, 0].max / 1000.0)
  end
end
