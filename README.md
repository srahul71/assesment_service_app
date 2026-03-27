# AI Service App

Rails service for an AI-assisted backend assignment. The app accepts API requests, persists request state, processes work in a background job, and is designed to avoid duplicate processing across retries, duplicate submissions, and concurrent execution.

## What This Builds

- `POST /api/v1/processing_requests`
  Creates or reuses an idempotent processing request.
- `GET /api/v1/processing_requests/:id`
  Returns the current state of the request.
- `POST /api/v1/processing_requests/:id/cancel`
  Cancels queued work immediately or marks in-flight work for cancellation.

The implementation uses:

- Rails 8
- PostgreSQL
- ActiveJob with `solid_queue`
- Row-level locking plus DB uniqueness constraints

## Design Summary

### 1. Idempotency

Each request must include an idempotency key, either in the `Idempotency-Key` header or the JSON body.

Creation flow:

1. Normalize the JSON payload.
2. Generate a SHA-256 checksum.
3. Attempt to insert a new `ProcessingRequest`.
4. If the unique index on `idempotency_key` already exists:
   - same checksum: return the existing request
   - different checksum: return `409 Conflict`

This prevents accidental duplicate records while still allowing safe client retries.

### 2. Request Lifecycle

`ProcessingRequest` moves through these statuses:

- `queued`
- `processing`
- `succeeded`
- `failed`
- `canceled`

The DB record also stores:

- original payload
- result payload
- attempt count
- timestamps for processing, completion, failure, and cancellation
- last error metadata

### 3. Retry Safety

`RequestProcessingJob` loads the request and delegates execution to `ProcessingRequests::Runner`.

The runner:

- acquires a row lock before changing state
- skips terminal requests
- increments attempts only when work actually starts
- retries retryable downstream failures up to `MAX_ATTEMPTS`
- avoids retrying permanent failures
- honors cancellation before and after downstream execution

### 4. Duplicate-Proof Downstream Simulation

The downstream integration is simulated by `DownstreamGateway`.

To model real-world idempotency with an external provider, the app persists a `DownstreamReceipt` with a unique `processing_request_id`. That means:

- a retry after a crash or timeout does not create a second downstream side effect
- repeated job executions remain safe

This specifically covers the tricky case where the downstream action succeeded, but the application failed before persisting success locally.

### 5. Concurrency Controls

Concurrency is handled with:

- unique DB index on `processing_requests.idempotency_key`
- unique DB index on `downstream_receipts.processing_request_id`
- `with_lock` on request state transitions
- job-level no-op behavior for already-terminal or already-processing records

This prevents duplicate processing caused by:

- double submits
- repeated client retries
- multiple workers picking up the same request
- retried jobs after partial failures

## Error Handling

HTTP responses intentionally map to the assignment requirements:

- `201 Created`: new request accepted and queued
- `200 OK`: request already exists in a terminal state, or queued work canceled immediately
- `202 Accepted`: duplicate request with same payload still in progress, or cancellation requested during processing
- `400 Bad Request`: invalid/missing payload or idempotency key
- `409 Conflict`: same idempotency key used for a different payload, or invalid cancellation transition
- `500 Internal Server Error`: unexpected unhandled failure

Retry policy:

- retry: transient downstream failures, deadlocks, unexpected non-terminal execution errors
- do not retry: permanent downstream failures, canceled requests, invalid requests, idempotency conflicts

## Example Requests

Create:

```bash
curl -X POST http://localhost:3000/api/v1/processing_requests \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: req-123" \
  -d '{
    "payload": {
      "order_id": "ord_123",
      "simulation": "success"
    }
  }'
```

Check status:

```bash
curl http://localhost:3000/api/v1/processing_requests/1
```

Cancel:

```bash
curl -X POST http://localhost:3000/api/v1/processing_requests/1/cancel
```

Supported simulation modes:

- `success`
- `slow_success`
- `transient_failure`
- `transient_failure_after_side_effect`
- `permanent_failure`

## Local Setup

```bash
bundle install
bin/rails db:create db:migrate
bin/jobs
bin/rails server
```

If your local PostgreSQL role is not the same as your shell user, set env vars first:

```bash
export PGUSER=your_postgres_user
export PGPASSWORD=your_postgres_password
export PGHOST=127.0.0.1
```

Then run:

```bash
bin/rails db:create db:migrate
bin/rails test
```

## Tests Included

- integration coverage for create, duplicate handling, conflict behavior, cancellation, and bad requests
- service coverage for retry-after-side-effect, permanent failures, cancellation precedence, and idempotent re-runs

## Notes / Tradeoffs

- I used `solid_queue` instead of Sidekiq to keep the app self-contained and easy to run in a fresh Rails 8 environment.
- The downstream integration is simulated in-process, but the `DownstreamReceipt` table models how an idempotent external call would be protected.
- Exponential backoff, metrics, and distributed tracing could be added next if this were moved toward production.

## Verification Status In This Environment

Code-level verification completed:

- Ruby syntax checks passed for the main service/controller files.

Full migration/test execution could not be completed in this container because PostgreSQL authentication is not configured for the available local roles. The app is set up to honor `PGUSER`, `PGPASSWORD`, and `PGHOST` so it can be run normally in a local environment with valid DB credentials.
# assesment_service_app
