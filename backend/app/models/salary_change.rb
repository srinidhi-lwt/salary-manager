# Records one change to an employee's pay, by adding one line to their pay
# history. If any rule fails, nothing is saved.
#
#   - It starts on the 1st of a month, from 2 months back to 3 months ahead,
#     and never before the latest line. A later start is upcoming: today's
#     salary stays as it is until then.
#   - While a change is upcoming, only a correction to it can be recorded.
#     The same once the employee is leaving.
#   - How much pay can change by: see RaiseLimit. Only a correction can
#     bring pay down.
#   - A promotion moves to a higher title in the same department.
#   - RSUs and variable pay leave the salary and title as they are. They
#     start this month or before: they are given, not planned.
#   - A contractor only gets raises: never a promotion, RSUs or variable pay.
class SalaryChange
  include ActiveModel::Model
  include ActiveModel::Attributes

  REASONS = %w[annual_raise promotion correction rsu_grant variable_pay].freeze
  # A correction only fixes a mistake.
  CONTRACTOR_REASONS = %w[annual_raise correction].freeze
  EXTRAS = SalaryHistory::EXTRAS
  # What the rsu_amount and variable_pay_amount columns hold.
  MOST_EXTRA = 10**12
  MONTHS_BACK = 2
  MONTHS_AHEAD = 3

  attribute :annual_salary, :decimal
  attribute :rsu_amount, :decimal
  attribute :variable_pay_amount, :decimal
  attribute :added_on, :date
  attribute :reason, :string
  attribute :note, :string

  attr_accessor :employee, :job_title, :recorded_by
  attr_reader :line
  attr_writer :today

  validates :employee, :added_on, :recorded_by, presence: true
  validates :reason, inclusion: { in: REASONS }
  validates :annual_salary, numericality: { greater_than: 0 }, unless: :extra?
  EXTRAS.each do |given_as, field|
    validates field, numericality: { greater_than: 0, less_than: MOST_EXTRA }, if: -> { reason == given_as }
  end
  validates :note, presence: { message: "is needed for a correction" }, if: :correction?
  validate :contractors_only_get_raises, if: -> { employee&.contractor? && reason.in?(REASONS) }
  validate :follows_the_rules, if: -> { employee && added_on && (annual_salary || extra?) && reason.in?(REASONS) }

  # What the form can offer an employee.
  class << self
    def latest_line(employee) = SalaryHistory.where(employee_id: employee.id).chronological.last

    def reasons_for(employee, today: Date.current)
      upcoming = latest_line(employee)&.added_on&.after?(today)
      return %w[correction] if employee.leaving? || upcoming
      return CONTRACTOR_REASONS if employee.contractor?

      months_for(employee, today:).any? { |month| month <= today } ? REASONS : REASONS - EXTRAS.keys
    end

    # The 1st of each month a change can start from, newest first. While a
    # change is upcoming, only its own month.
    def months_for(employee, today: Date.current)
      latest = latest_line(employee)&.added_on or return []
      return [ latest ] if latest > today

      after_latest = latest.day == 1 ? latest : latest.next_month.beginning_of_month
      first = [ after_latest, today.beginning_of_month.months_ago(MONTHS_BACK) ].max
      (first..today.beginning_of_month.months_since(MONTHS_AHEAD)).select { |day| day.day == 1 }.reverse
    end

    # The most a raise can go to from each of those months.
    def highest_by_month(employee, today: Date.current)
      months = months_for(employee, today:)
      return {} if months.empty?

      limit = RaiseLimit.new(SalaryHistory.where(employee_id: employee.id).chronological.to_a)
      months.index_with { |month| limit.highest(month) }
    end
  end

  def today = @today || Date.current

  # The rules are checked while the employee is locked. Checked before it,
  # two raises saved at the same moment could each be within the limit and
  # together go past it.
  def save
    return valid? unless employee

    employee.with_lock do
      @lines = nil
      next false unless valid?

      @line = employee.salary_histories.create!(
        country: employee.country, currency: employee.currency, job_title: new_job_title,
        annual_salary: extra? ? latest.annual_salary : annual_salary, **extra, added_on:, reason:, note: note.presence, recorded_by:
      )
      true
    end
  end

  private

  def lines = @lines ||= SalaryHistory.where(employee_id: employee.id).chronological.to_a
  # The line the change follows, which may be upcoming.
  def latest = lines.last
  def upcoming? = latest.added_on > today
  def correction? = reason == "correction"
  def extra? = EXTRAS.key?(reason)
  # The one amount an extra gives, by its column: { rsu_amount: 50_000 }.
  def extra = extra? ? { EXTRAS[reason] => public_send(EXTRAS[reason]) } : {}
  def new_job_title = extra? ? latest.job_title : job_title || latest.job_title

  def contractors_only_get_raises
    errors.add(:reason, "can't be this for a contractor: they only get raises") unless reason.in?(CONTRACTOR_REASONS)
  end

  def follows_the_rules
    if latest.nil?
      errors.add(:base, "#{employee.full_name} has no pay recorded yet")
    elsif employee.leaving? && !correction?
      errors.add(:base, "#{employee.full_name} is on notice or has left; only a correction can be recorded")
    elsif upcoming? && !correction?
      errors.add(:base, "#{employee.full_name} already has a change from #{day(latest.added_on)} coming up; " \
                        "only a correction to it can be recorded")
    else
      check_date
      check_job_title
      extra? ? check_extra : check_pay
    end
  end

  def check_date
    this_month = today.beginning_of_month
    errors.add(:added_on, "must be the 1st of a month") unless added_on.day == 1
    if upcoming? && added_on != latest.added_on
      errors.add(:added_on, "must be #{day(latest.added_on)}, to correct the change coming up then")
    elsif added_on >= this_month.months_since(MONTHS_AHEAD + 1)
      errors.add(:added_on, "can be at most #{MONTHS_AHEAD} months ahead")
    elsif extra? && added_on > this_month
      errors.add(:added_on, "can't be ahead for RSUs or variable pay")
    elsif added_on < this_month.months_ago(MONTHS_BACK)
      errors.add(:added_on, "can be at most #{MONTHS_BACK} months back")
    end
    errors.add(:added_on, "can't be before the current salary's date") if added_on < latest.added_on
  end

  def check_job_title
    case reason
    when "annual_raise"
      errors.add(:job_title, "can only change with a promotion or a correction") if new_job_title != latest.job_title
    when "promotion"
      if !new_job_title.senior_to?(latest.job_title)
        errors.add(:job_title, "must be more senior for a promotion")
      elsif new_job_title.department_id != latest.job_title.department_id
        errors.add(:job_title, "must be in the same department for a promotion")
      end
    end
  end

  def check_extra
    extra.each { |field, amount| errors.add(field, "can have at most 2 decimals") if amount && amount != amount.round(2) }
  end

  def check_pay
    return errors.add(:annual_salary, "can have at most 2 decimals") if annual_salary != annual_salary.round(2)

    correction? ? check_correction : check_raise
  end

  def check_correction
    range = RaiseLimit.new(lines).correction_range
    if annual_salary == latest.annual_salary && new_job_title == latest.job_title
      errors.add(:base, "A correction must change the salary or the job title")
    elsif !range.cover?(annual_salary)
      errors.add(:annual_salary, "must be within #{RaiseLimit::PERCENT}% of the current salary: #{money(range.begin)} to #{money(range.end)}")
    end
  end

  def check_raise
    limit = RaiseLimit.new(lines)
    range = limit.raise_range(added_on)
    percent = "#{RaiseLimit::PERCENT}%"
    if annual_salary <= latest.annual_salary
      errors.add(:annual_salary, "must be more than the current salary")
    elsif range.end < range.begin
      errors.add(:annual_salary, "can't go up from then: raises in the last #{RaiseLimit::MONTHS} months already add up to #{percent}")
    elsif annual_salary > range.end && limit.used(added_on) > 1
      errors.add(:annual_salary, "can be at most #{money(range.end)}: raises in the last #{RaiseLimit::MONTHS} months can add up to #{percent}")
    elsif annual_salary > range.end
      errors.add(:annual_salary, "can be at most #{percent} more than the current salary: up to #{money(range.end)}")
    end
  end

  def day(date) = date.strftime("%-d %b %Y")

  def money(amount)
    whole = (amount % 1).zero? ? amount.to_i : format("%.2f", amount)
    "#{latest.currency} #{ActiveSupport::NumberHelper.number_to_delimited(whole)}"
  end
end
