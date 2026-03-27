class CreateDownstreamReceipts < ActiveRecord::Migration[8.1]
  def change
    create_table :downstream_receipts do |t|
      t.references :processing_request, null: false, foreign_key: true, index: { unique: true }
      t.string :external_reference, null: false
      t.jsonb :response_payload, null: false, default: {}

      t.timestamps
    end

    add_index :downstream_receipts, :external_reference, unique: true
  end
end
