# Finds employees: one search box plus filters, sorted and paged in the
# database so it stays fast at 10,000 employees.
class EmployeeSearch
  include ListParams

  STATUSES = %w[active on_notice left all].freeze
  TENURE_YEARS = { "1" => 1, "3" => 3, "5" => 5, "6" => 6, "10" => 10 }.freeze
  SORTS = %w[name joined salary].freeze
  DEFAULT_PER_PAGE = 50
  MAX_PER_PAGE = 100

  Result = Data.define(:employees, :total, :page, :per_page)

  def initialize(params, today: Date.current)
    @params = params
    @today = today
  end

  def call
    scope = filtered
    total = scope.count
    employees = sorted(scope)
                .includes(:country, :upcoming_salary, current_salary: { job_title: :department })
                .limit(per_page).offset((page - 1) * per_page)

    Result.new(employees:, total:, page:, per_page:)
  end

  # Everyone the filters find, in the same order, for the download.
  def everyone = sorted(filtered).includes(:country, current_salary: { job_title: :department })

  private

  attr_reader :params, :today

  def filtered
    scope = by_status(Employee.joins(current_salary: :job_title))
    scope = scope.where(country_id: Country.where(code: list(:country)).select(:id)) if list(:country).any?
    scope = scope.where(job_titles: { department_id: list(:department) }) if list(:department).any?
    scope = scope.where(current_salaries: { job_title_id: list(:job_title) }) if list(:job_title).any?
    scope = scope.where(employment_type: text(:employment_type)) if text(:employment_type).in?(Employee::EMPLOYMENT_TYPES)
    scope = by_tenure(scope)
    by_search(scope)
  end

  def by_status(scope)
    case status
    when "active" then scope.merge(Employee.active(today))
    when "on_notice" then scope.merge(Employee.on_notice(today))
    when "left" then scope.merge(Employee.exited(today))
    else scope
    end
  end

  # Years at ACME are counted to today, or to the last working day once it
  # has passed.
  def by_tenure(scope)
    tenure = text(:tenure)

    if tenure == "under_1"
      scope.where("employees.joined_on > #{years_before_end(1)}")
    elsif (years = TENURE_YEARS[tenure])
      scope.where("employees.joined_on <= #{years_before_end(years)}")
    else
      scope
    end
  end

  def years_before_end(years)
    today_sql = "CAST(#{Employee.connection.quote(today.iso8601)} AS date)"
    "CAST(LEAST(COALESCE(employees.last_working_day, #{today_sql}), #{today_sql}) - INTERVAL '#{Integer(years)} years' AS date)"
  end

  # Digits or an ACM- code find that one employee; anything else matches
  # any part of the name or email, ignoring capitals.
  def by_search(scope)
    query = text(:q)
    return scope if query.empty?

    id = query.match?(/\A\d+\z/) ? query.to_i : Employee.id_from_code(query)
    return scope.where(id:) if id

    pattern = "%#{Employee.sanitize_sql_like(query.downcase)}%"
    scope.where("LOWER(employees.full_name) LIKE :p OR employees.email LIKE :p", p: pattern)
  end

  def sorted(scope)
    direction = text(:dir) == "desc" ? :desc : :asc

    case sort
    when "joined" then scope.order(joined_on: direction, id: direction)
    when "salary" then scope.order(CurrentSalary.arel_table[:annual_salary].public_send(direction), id: direction)
    else scope.order(full_name: direction, id: direction)
    end
  end

  def status = text(:status).presence_in(STATUSES) || "active"

  # Salaries in different currencies can't be ranked together, so salary
  # sorting only applies when exactly one country is chosen.
  def sort
    requested = text(:sort).presence_in(SORTS) || "name"
    requested == "salary" && list(:country).size != 1 ? "name" : requested
  end

  def per_page = number(:per_page, DEFAULT_PER_PAGE).clamp(1, MAX_PER_PAGE)
end
