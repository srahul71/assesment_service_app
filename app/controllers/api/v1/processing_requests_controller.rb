module Api
  module V1
    class ProcessingRequestsController < Api::BaseController
      def create
        result = ProcessingRequests::Create.new(
          idempotency_key: idempotency_key,
          payload: request_payload
        ).call

        render_processing_request(result.processing_request, status: result.http_status)
      end

      def show
        render_processing_request(processing_request, status: :ok)
      end

      def cancel
        status = ProcessingRequests::Cancel.new(processing_request).call
        render_processing_request(processing_request.reload, status: status)
      end

      private

      def processing_request
        @processing_request ||= ProcessingRequest.find(params[:id])
      end

      def idempotency_key
        request.headers["Idempotency-Key"].presence || params[:idempotency_key]
      end

      def request_payload
        params.require(:payload).permit!.to_h
      end
    end
  end
end
