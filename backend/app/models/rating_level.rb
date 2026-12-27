# One step on the rating scale: 6 to 10, out of 10.
class RatingLevel < ApplicationRecord
  LOWEST_SCORE = 6
  PROMOTION_FROM_SCORE = 8

  validates :score, numericality: { only_integer: true, greater_than_or_equal_to: LOWEST_SCORE }, uniqueness: true
  validates :out_of, numericality: { only_integer: true, greater_than_or_equal_to: :score }
  validates :label, presence: true

  scope :by_score, -> { order(:score) }

  def promotion_allowed? = score >= PROMOTION_FROM_SCORE
end
