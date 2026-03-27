class CreateProcessingRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :processing_requests do |t|
      t.string :idempotency_key, null: false
      t.string :payload_checksum, null: false
      t.string :status, null: false, default: "queued"
      t.jsonb :payload, null: false, default: {}
      t.jsonb :result_payload
      t.integer :attempts_count, null: false, default: 0
      t.datetime :processing_started_at
      t.datetime :completed_at
      t.datetime :failed_at
      t.datetime :canceled_at
      t.datetime :cancellation_requested_at
      t.string :last_error_code
      t.string :last_error_class
      t.text :last_error_message

      t.timestamps
    end

    add_index :processing_requests, :idempotency_key, unique: true
    add_index :processing_requests, :status
    add_check_constraint :processing_requests,
                         "attempts_count >= 0",
                         name: "processing_requests_attempts_count_non_negative"
  end
end
