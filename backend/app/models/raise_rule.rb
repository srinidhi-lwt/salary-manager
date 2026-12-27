# What everyone in one country and department with one rating gets in one
# cycle: a raise, what a promotion adds (ratings 8 to 10), variable pay and
# RSUs in the country's money (0 is none). It points at the rule line that
# set it. The latest row for each combination is in force.
class RaiseRule < ApplicationRecord
  include AppendOnly

  belongs_to :review_cycle
  belongs_to :country
  belongs_to :department
  belongs_to :rating_level
  belongs_to :raise_rule_batch
  belongs_to :raise_rule_line

  validates :raise_percent, presence: true, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }
  validates :promotion_extra_percent, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 },
                                      allow_nil: true
  validates :rsu_amount, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :variable_pay_amount, presence: true, numericality: { greater_than_or_equal_to: 0 }

  # The rule in force for each combination: its latest row.
  scope :current, lambda {
    where(<<~SQL.squish)
      NOT EXISTS (
        SELECT 1 FROM raise_rules later
        WHERE later.review_cycle_id = raise_rules.review_cycle_id AND later.country_id = raise_rules.country_id
          AND later.department_id = raise_rules.department_id AND later.rating_level_id = raise_rules.rating_level_id
          AND later.id > raise_rules.id
      )
    SQL
  }
end
