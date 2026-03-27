require "test_helper"

class ProcessingRequestsFlowTest < ActionDispatch::IntegrationTest
  setup do
    clear_enqueued_jobs
    clear_performed_jobs
  end

  test "creates a processing request and enqueues work" do
    assert_difference("ProcessingRequest.count", 1) do
      post api_v1_processing_requests_path,
           params: {
             payload: {
               order_id: "ord_123",
               simulation: "success"
             }
           },
           headers: { "Idempotency-Key" => "idem-123" },
           as: :json
    end

    assert_response :created
    assert_equal "queued", response.parsed_body.dig("data", "status")
    assert_equal 1, enqueued_jobs.count
  end

  test "returns accepted for a duplicate request with the same payload" do
    ProcessingRequests::Create.new(
      idempotency_key: "idem-duplicate",
      payload: { order_id: "ord_1", simulation: "success" }
    ).call

    assert_no_difference("ProcessingRequest.count") do
      post api_v1_processing_requests_path,
           params: {
             payload: {
               order_id: "ord_1",
               simulation: "success"
             }
           },
           headers: { "Idempotency-Key" => "idem-duplicate" },
           as: :json
    end

    assert_response :accepted
  end

  test "returns conflict when the idempotency key is reused with a different payload" do
    ProcessingRequests::Create.new(
      idempotency_key: "idem-conflict",
      payload: { order_id: "ord_1", simulation: "success" }
    ).call

    post api_v1_processing_requests_path,
         params: {
           payload: {
             order_id: "ord_2",
             simulation: "success"
           }
         },
         headers: { "Idempotency-Key" => "idem-conflict" },
         as: :json

    assert_response :conflict
    assert_equal "idempotency_conflict", response.parsed_body.dig("error", "code")
  end

  test "cancels a queued request" do
    result = ProcessingRequests::Create.new(
      idempotency_key: "idem-cancel",
      payload: { order_id: "ord_cancel", simulation: "success" }
    ).call

    post cancel_api_v1_processing_request_path(result.processing_request), as: :json

    assert_response :ok
    assert_equal "canceled", result.processing_request.reload.status
  end

  test "returns bad request when payload is missing" do
    post api_v1_processing_requests_path,
         params: {},
         headers: { "Idempotency-Key" => "idem-missing" },
         as: :json

    assert_response :bad_request
  end
end
