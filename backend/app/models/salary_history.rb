# One line in an employee's pay history. A pay change adds a line and never
# touches an earlier one, so a mistake is fixed by a correction after it.
# A line dated after today is upcoming until its date.
#
# A line from an appraisal cycle can also carry variable pay (cash for one
# year) and RSUs (a grant, added to what the employee holds); a joining line
# can carry variable pay. HR can also give either by hand: a line of its own
# (rsu_grant, variable_pay) that repeats the salary and title. Neither is
# ever part of the yearly salary.
class SalaryHistory < ApplicationRecord
  include AppendOnly

  REASONS = %w[joining annual_raise promotion correction rsu_grant variable_pay].freeze
  # The lines that leave the pay as it was, and the amount each one gives.
  EXTRAS = { "rsu_grant" => :rsu_amount, "variable_pay" => :variable_pay_amount }.freeze

  belongs_to :employee
  belongs_to :country
  belongs_to :job_title
  belongs_to :recorded_by, class_name: "User"
  # The cycle that added this line; empty when HR recorded it.
  belongs_to :review_cycle, optional: true

  validates :annual_salary, numericality: { greater_than: 0 }
  validates :currency, format: { with: /\A[A-Z]{3}\z/ }
  validates :added_on, presence: true
  validates :reason, inclusion: { in: REASONS }
  validates :note, presence: { message: "is needed for a correction" }, if: -> { reason == "correction" }
  validates :variable_pay_amount, :rsu_amount, numericality: { greater_than: 0 }, allow_nil: true
  validates :rsu_amount, presence: true, if: -> { reason == "rsu_grant" }
  validates :variable_pay_amount, presence: true, if: -> { reason == "variable_pay" }
  validate :at_most_two_decimals
  validate :extras_only_where_they_are_given

  # Two lines can share a date; then the one saved later comes later.
  scope :chronological, -> { order(:added_on, :id) }

  # An amount for JSON, as a number (a decimal would go out as text).
  def self.money(amount) = amount&.to_f

  def extra? = EXTRAS.key?(reason)

  private

  # Pay is exact, never rounded. Checked on the value as given, because the
  # column itself would quietly round it.
  def at_most_two_decimals
    %i[annual_salary variable_pay_amount rsu_amount].each do |field|
      given = BigDecimal(read_attribute_before_type_cast(field).to_s, exception: false)
      errors.add(field, "can have at most 2 decimals") if given && given != given.round(2)
    end
  end

  def extras_only_where_they_are_given
    return if review_cycle_id

    errors.add(:rsu_amount, "can only be on an appraisal cycle line or an RSU grant") if rsu_amount && reason != "rsu_grant"
    return if variable_pay_amount.nil? || reason.in?(%w[joining variable_pay])

    errors.add(:variable_pay_amount, "can only be on a joining line, an appraisal cycle line or a variable pay line")
  end
end
