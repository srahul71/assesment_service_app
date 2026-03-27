module ProcessingRequests
  class Cancel
    class Conflict < StandardError; end

    def initialize(processing_request)
      @processing_request = processing_request
    end

    def call
      result = nil

      @processing_request.with_lock do
        raise Conflict, "Request is already finished" if @processing_request.terminal?
        raise Conflict, "Cancellation has already been requested" if @processing_request.cancellation_requested?

        @processing_request.cancellation_requested_at = Time.current

        if @processing_request.queued?
          @processing_request.status = "canceled"
          @processing_request.canceled_at = Time.current
          @processing_request.completed_at = @processing_request.canceled_at
          result = :ok
        else
          result = :accepted
        end

        @processing_request.save!
      end

      result
    end
  end
end
