class ProcessingRequest < ApplicationRecord
  MAX_ATTEMPTS = 3
  TERMINAL_STATUSES = %w[succeeded failed canceled].freeze

  has_one :downstream_receipt, dependent: :destroy

  validates :idempotency_key, presence: true
  validates :payload_checksum, presence: true
  validates :status, presence: true, inclusion: { in: %w[queued processing succeeded failed canceled] }
  validates :attempts_count, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: MAX_ATTEMPTS }

  scope :terminal, -> { where(status: TERMINAL_STATUSES) }

  def queued?
    status == "queued"
  end

  def processing?
    status == "processing"
  end

  def succeeded?
    status == "succeeded"
  end

  def failed?
    status == "failed"
  end

  def canceled?
    status == "canceled"
  end

  def terminal?
    TERMINAL_STATUSES.include?(status)
  end

  def cancellation_requested?
    cancellation_requested_at.present?
  end

  def cancelable?
    queued? || processing?
  end

  def duplicate_payload?(checksum)
    payload_checksum == checksum
  end
end
