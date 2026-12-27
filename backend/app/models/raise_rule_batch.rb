# One Apply by HR: the whole rule set for a cycle as it stood then. The
# latest batch is the rule set in force; earlier ones are its history.
class RaiseRuleBatch < ApplicationRecord
  include AppendOnly

  belongs_to :review_cycle
  belongs_to :created_by, class_name: "User"
  has_many :lines, -> { order(:position) }, class_name: "RaiseRuleLine", dependent: :restrict_with_exception,
                                            inverse_of: :raise_rule_batch

  scope :newest_first, -> { order(id: :desc) }
end
