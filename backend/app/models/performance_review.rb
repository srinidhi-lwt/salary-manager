# An employee's rating in one cycle, and whether they were promoted.
class PerformanceReview < ApplicationRecord
  include AppendOnly

  belongs_to :review_cycle
  belongs_to :employee
  belongs_to :rating_level

  validates :rated_on, presence: true
  validates :employee_id, uniqueness: { scope: :review_cycle_id, message: "already has a review in this cycle" }
  validate :promotion_needs_a_high_enough_rating, if: -> { promoted && rating_level }

  private

  def promotion_needs_a_high_enough_rating
    errors.add(:promoted, "needs a rating of #{RatingLevel::PROMOTION_FROM_SCORE} or more") unless rating_level.promotion_allowed?
  end
end
