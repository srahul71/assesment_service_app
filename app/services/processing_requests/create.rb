module ProcessingRequests
  class Create
    Result = Struct.new(:processing_request, :http_status, :created, keyword_init: true)

    class InvalidRequest < StandardError; end
    class ConflictingIdempotencyKey < StandardError; end

    def initialize(idempotency_key:, payload:)
      @idempotency_key = idempotency_key.to_s.strip
      @payload = payload.deep_stringify_keys
    end

    def call
      validate!

      checksum = Checksum.call(@payload)
      created = false

      record = begin
        ProcessingRequest.create!(
          idempotency_key: @idempotency_key,
          payload_checksum: checksum,
          payload: @payload
        ).tap { created = true }
      rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
        existing = ProcessingRequest.find_by!(idempotency_key: @idempotency_key)
        raise ConflictingIdempotencyKey unless existing.duplicate_payload?(checksum)

        existing
      end

      RequestProcessingJob.perform_later(record.id) if created

      Result.new(
        processing_request: record,
        http_status: created ? :created : status_for(record),
        created: created
      )
    end

    private

    def validate!
      raise InvalidRequest, "Idempotency key is required" if @idempotency_key.blank?
      raise InvalidRequest, "Payload must be a JSON object" unless @payload.is_a?(Hash)
      raise InvalidRequest, "Payload is required" if @payload.empty?
    end

    def status_for(record)
      record.terminal? ? :ok : :accepted
    end
  end
end
