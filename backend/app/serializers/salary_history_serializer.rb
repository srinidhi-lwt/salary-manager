# One line of an employee's pay history. current: whether it is today's
# salary, which the caller works out from the whole history.
class SalaryHistorySerializer
  def initialize(line, current:, today: Date.current)
    @line = line
    @current = current
    @today = today
  end

  def as_json(*)
    {
      **@line.slice(:id, :added_on, :reason, :note, :currency).symbolize_keys,
      annual_salary: SalaryHistory.money(@line.annual_salary),
      job_title: @line.job_title.title,
      department: @line.job_title.department.name,
      is_current: @current,
      upcoming: @line.added_on > @today,
      recorded_on: @line.created_at.to_date,
      recorded_by: @line.recorded_by.name,
      review_cycle: @line.review_cycle&.name,
      variable_pay_amount: SalaryHistory.money(@line.variable_pay_amount),
      rsu_amount: SalaryHistory.money(@line.rsu_amount)
    }
  end
end
