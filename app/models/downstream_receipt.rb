class DownstreamReceipt < ApplicationRecord
  belongs_to :processing_request

  validates :external_reference, presence: true, uniqueness: true
end
