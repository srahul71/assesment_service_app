# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_03_27_140100) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "downstream_receipts", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "external_reference", null: false
    t.bigint "processing_request_id", null: false
    t.jsonb "response_payload", default: {}, null: false
    t.datetime "updated_at", null: false
    t.index ["external_reference"], name: "index_downstream_receipts_on_external_reference", unique: true
    t.index ["processing_request_id"], name: "index_downstream_receipts_on_processing_request_id", unique: true
  end

  create_table "processing_requests", force: :cascade do |t|
    t.integer "attempts_count", default: 0, null: false
    t.datetime "canceled_at"
    t.datetime "cancellation_requested_at"
    t.datetime "completed_at"
    t.datetime "created_at", null: false
    t.datetime "failed_at"
    t.string "idempotency_key", null: false
    t.string "last_error_class"
    t.string "last_error_code"
    t.text "last_error_message"
    t.jsonb "payload", default: {}, null: false
    t.string "payload_checksum", null: false
    t.datetime "processing_started_at"
    t.jsonb "result_payload"
    t.string "status", default: "queued", null: false
    t.datetime "updated_at", null: false
    t.index ["idempotency_key"], name: "index_processing_requests_on_idempotency_key", unique: true
    t.index ["status"], name: "index_processing_requests_on_status"
    t.check_constraint "attempts_count >= 0", name: "processing_requests_attempts_count_non_negative"
  end

  add_foreign_key "downstream_receipts", "processing_requests"
end
