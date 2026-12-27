# One line in an employee's pay history. A pay change adds a line and never
# touches an earlier one, so a mistake is fixed by a correction after it.
# A line dated after today is upcoming until its date.
class SalaryHistory < ApplicationRecord
  include AppendOnly

  REASONS = %w[joining annual_raise promotion correction].freeze

  belongs_to :employee
  belongs_to :country
  belongs_to :job_title
  belongs_to :recorded_by, class_name: "User"

  validates :annual_salary, numericality: { greater_than: 0 }
  validates :currency, format: { with: /\A[A-Z]{3}\z/ }
  validates :added_on, presence: true
  validates :reason, inclusion: { in: REASONS }
  validates :note, presence: { message: "is needed for a correction" }, if: -> { reason == "correction" }
  validate :at_most_two_decimals

  # Two lines can share a date; then the one saved later comes later.
  scope :chronological, -> { order(:added_on, :id) }

  # An amount for JSON, as a number (a decimal would go out as text).
  def self.money(amount) = amount&.to_f

  private

  # Pay is exact, never rounded. Checked on the value as given, because the
  # column itself would quietly round it.
  def at_most_two_decimals
    given = BigDecimal(read_attribute_before_type_cast(:annual_salary).to_s, exception: false)
    errors.add(:annual_salary, "can have at most 2 decimals") if given && given != given.round(2)
  end
end
