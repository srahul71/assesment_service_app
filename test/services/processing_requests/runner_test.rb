require "test_helper"

module ProcessingRequests
  class RunnerTest < ActiveSupport::TestCase
    setup do
      clear_enqueued_jobs
      clear_performed_jobs
    end

    test "retry after downstream side effect does not duplicate the downstream receipt" do
      request = ProcessingRequest.create!(
        idempotency_key: "runner-retry",
        payload_checksum: Checksum.call(order_id: "ord_1", simulation: "transient_failure_after_side_effect"),
        payload: { order_id: "ord_1", simulation: "transient_failure_after_side_effect" }
      )

      Runner.new(request).call

      assert_equal "queued", request.reload.status
      assert_equal 1, request.attempts_count
      assert_equal 1, DownstreamReceipt.count
      assert_equal 1, enqueued_jobs.count

      Runner.new(request).call

      assert_equal "succeeded", request.reload.status
      assert_equal 2, request.attempts_count
      assert_equal 1, DownstreamReceipt.count
    end

    test "permanent failures do not retry" do
      request = ProcessingRequest.create!(
        idempotency_key: "runner-permanent",
        payload_checksum: Checksum.call(order_id: "ord_2", simulation: "permanent_failure"),
        payload: { order_id: "ord_2", simulation: "permanent_failure" }
      )

      Runner.new(request).call

      assert_equal "failed", request.reload.status
      assert_equal "permanent_failure", request.last_error_code
      assert_equal 1, request.attempts_count
      assert_empty enqueued_jobs
    end

    test "cancellation requested during processing wins over a successful downstream response" do
      request = ProcessingRequest.create!(
        idempotency_key: "runner-cancel",
        payload_checksum: Checksum.call(order_id: "ord_3", simulation: "success"),
        payload: { order_id: "ord_3", simulation: "success" }
      )

      gateway = Class.new do
        def initialize(processing_request)
          @processing_request = processing_request
        end

        def call(_processing_request)
          @processing_request.update!(cancellation_requested_at: Time.current)
          { external_reference: "ext_runner_cancel" }
        end
      end.new(request)

      Runner.new(request, gateway: gateway).call

      assert_equal "canceled", request.reload.status
      assert request.canceled_at.present?
    end

    test "re-running a completed request is a no-op" do
      request = ProcessingRequest.create!(
        idempotency_key: "runner-skip",
        payload_checksum: Checksum.call(order_id: "ord_4", simulation: "success"),
        payload: { order_id: "ord_4", simulation: "success" },
        status: "succeeded",
        completed_at: Time.current
      )

      Runner.new(request).call

      assert_equal 0, DownstreamReceipt.count
      assert_equal 0, request.reload.attempts_count
    end
  end
end
