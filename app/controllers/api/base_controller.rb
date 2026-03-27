module Api
  class BaseController < ActionController::API
    rescue_from ActionController::ParameterMissing do |error|
      render_error(error.message, :bad_request, code: "missing_parameter")
    end

    rescue_from ProcessingRequests::Create::InvalidRequest do |error|
      render_error(error.message, :bad_request, code: "invalid_request")
    end

    rescue_from ProcessingRequests::Create::ConflictingIdempotencyKey do |error|
      render_error(error.message.presence || "Idempotency key is already used for a different payload",
                   :conflict,
                   code: "idempotency_conflict")
    end

    rescue_from ProcessingRequests::Cancel::Conflict do |error|
      render_error(error.message, :conflict, code: "cancellation_conflict")
    end

    rescue_from ActiveRecord::RecordNotFound do
      render_error("Record not found", :not_found, code: "not_found")
    end

    private

    def render_error(message, status, code:)
      render json: { error: { code: code, message: message } }, status: status
    end

    def render_processing_request(processing_request, status:)
      render json: { data: serialize_processing_request(processing_request) }, status: status
    end

    def serialize_processing_request(processing_request)
      {
        id: processing_request.id,
        idempotency_key: processing_request.idempotency_key,
        status: processing_request.status,
        attempts_count: processing_request.attempts_count,
        cancellation_requested: processing_request.cancellation_requested?,
        payload: processing_request.payload,
        result_payload: processing_request.result_payload,
        last_error: {
          code: processing_request.last_error_code,
          class: processing_request.last_error_class,
          message: processing_request.last_error_message
        }.compact,
        timestamps: {
          created_at: processing_request.created_at,
          updated_at: processing_request.updated_at,
          processing_started_at: processing_request.processing_started_at,
          completed_at: processing_request.completed_at,
          failed_at: processing_request.failed_at,
          canceled_at: processing_request.canceled_at
        }.compact
      }
    end
  end
end
