module Api
  class EmployeesController < ApplicationController
    # GET /api/employees: one page of the employees the filters find.
    def index
      result = EmployeeSearch.new(params).call

      render json: {
        employees: result.employees.map { |employee| EmployeeSerializer.new(employee).as_json },
        meta: { total: result.total, page: result.page, per_page: result.per_page }
      }
    end

    HEADINGS = [ "Code", "Name", "Email", "Status", "Country", "Department", "Job title", "Employment type", "Joined",
                 "Last working day", "Currency", "Yearly salary" ].freeze
    STATUSES = { "active" => "Active", "on_notice" => "On notice", "exited" => "Left" }.freeze
    TYPES = { "full_time" => "Full-time", "contractor" => "Contractor" }.freeze

    # GET /api/employees/export: everyone the same filters find, for Excel.
    def export
      rows = EmployeeSearch.new(params).everyone.map do |employee|
        pay = employee.current_salary
        [ employee.code, employee.full_name, employee.email, STATUSES.fetch(employee.status), employee.country.name,
          pay.job_title.department.name, pay.job_title.title, TYPES.fetch(employee.employment_type), employee.joined_on,
          employee.last_working_day, pay.currency, pay.annual_salary ]
      end
      send_spreadsheet("employees-and-salaries", HEADINGS, rows)
    end

    # GET /api/employees/:id: one employee with their whole pay history,
    # oldest first, and what the pay change form can offer them.
    def show
      employee = Employee.includes(:country, current_salary: { job_title: :department }).find(params[:id])
      today = Date.current
      history = employee.salary_histories.includes(:recorded_by, :review_cycle, job_title: :department).to_a
      # RSUs and variable pay given by hand don't change pay: the line that
      # set the pay is current.
      pay_lines = history.reject(&:extra?)
      current = pay_lines.reverse.find { |line| line.added_on <= today }

      render json: {
        employee: EmployeeSerializer.new(employee).as_json,
        salary_history: history.map { |line| SalaryHistorySerializer.new(line, current: line.equal?(current), today:).as_json },
        pay_change: history.any? ? pay_change_options(employee, pay_lines.last, history) : nil,
        performance_reviews: performance_reviews(employee)
      }
    end

    private

    # Newest first.
    def performance_reviews(employee)
      employee.performance_reviews.joins(:review_cycle).includes(:review_cycle, :rating_level).order("review_cycles.starts_on DESC").map do |review|
        { review_cycle: review.review_cycle.name, score: review.rating_level.score, out_of: review.rating_level.out_of,
          label: review.rating_level.label, promoted: review.promoted, rated_on: review.rated_on }
      end
    end

    # base: the line a change follows, which may be upcoming.
    def pay_change_options(employee, base, history)
      titles = JobTitle.where(department_id: base.job_title.department_id).order(:level)
      given = history.select { |line| line.added_on <= Date.current }
      choices = ->(list) { list.map { |title| { id: title.id, title: title.title } } }

      {
        reasons: SalaryChange.reasons_for(employee),
        months: SalaryChange.months_for(employee),
        rsus_held: SalaryHistory.money(given.sum { |line| line.rsu_amount.to_d }),
        # Paid once, so only the last 12 months count.
        variable_pay_last_year: SalaryHistory.money(given.select { |line| line.added_on > 1.year.ago.to_date }.sum { |line| line.variable_pay_amount.to_d }),
        max_change_percent: RaiseLimit::PERCENT,
        highest_by_month: SalaryChange.highest_by_month(employee).transform_values { |pay| SalaryHistory.money(pay) },
        base: { annual_salary: SalaryHistory.money(base.annual_salary), added_on: base.added_on, job_title: base.job_title.title,
                upcoming: base.added_on > Date.current },
        current_job_title_id: base.job_title_id,
        promotion_titles: choices[titles.select { |title| title.senior_to?(base.job_title) }],
        correction_titles: choices[titles]
      }
    end
  end
end
