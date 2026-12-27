# A cycle's review page, for one country and one department at a time. The
# source is a CyclePublication (a draft) or a PublishedCycle.
#
# It opens on the country with the most employees and its first department,
# A to Z, unless the page asks for others. all_people and all_promotions
# are for the whole cycle: publishing is never for one department.
class PublicationSerializer
  PAGE_SIZE = 50

  def initialize(source, cycle, country_id: nil, department_id: nil, page: 1)
    @source = source
    @cycle = cycle
    @asked_country = country_id
    @asked_department = department_id
    @page = page
  end

  def as_json(*)
    {
      published: @source.is_a?(PublishedCycle) ? { by: @source.published_by, at: @source.published_at } : nil,
      problems: @source.problems,
      months_early: @cycle.draft? ? @cycle.months_until_raise : 0,
      set_aside: @source.set_aside.map { |one| { employee_id: one.employee.id, full_name: one.employee.full_name, reason: one.reason } },
      all_people: @source.lines.size,
      all_promotions: @source.lines.count(&:promoted?),
      country_id:, department_id:, countries:, departments:,
      people: shown.size,
      promotions: shown.count(&:promoted?),
      not_rated: shown.count { |line| !line.rated },
      no_raise: shown.count { |line| line.percent.zero? },
      by_currency: shown.group_by { |line| line.base.currency }.sort.map { |currency, lines| totals(currency, lines) },
      page: @page, per_page: PAGE_SIZE,
      lines: shown.drop((@page - 1) * PAGE_SIZE).first(PAGE_SIZE).map { |line| line_json(line) }
    }
  end

  private

  def countries = @countries ||= tally(@source.lines) { |line| line.employee.country }.sort_by { |row| [ -row[:people], row[:name] ] }
  def departments = @departments ||= tally(in_country) { |line| line.job_title.department }.sort_by { |row| row[:name] }

  def country_id = pick(@asked_country, countries)
  def department_id = pick(@asked_department, departments)
  def pick(asked, choices) = choices.pluck(:id).then { |ids| ids.include?(asked) ? asked : ids.first }

  def in_country = @in_country ||= @source.lines.select { |line| line.employee.country_id == country_id }

  def shown
    @shown ||= in_country.select { |line| line.job_title.department_id == department_id }.sort_by { |line| [ line.employee.full_name, line.employee.id ] }
  end

  def tally(lines, &)
    lines.group_by(&).map { |it, group| { id: it.id, name: it.name, people: group.size } }
  end

  # RSUs add up, so what an employee held before is every earlier grant.
  def rsus_held
    @rsus_held ||= SalaryHistory.where(employee_id: shown.map { |line| line.employee.id }, added_on: ...@cycle.raise_effective_on)
                                .where.not(rsu_amount: nil).group(:employee_id).sum(:rsu_amount)
  end

  def totals(currency, lines)
    sum = ->(&amount) { SalaryHistory.money(lines.sum { |line| amount[line].to_d }) }
    {
      currency:, people: lines.size,
      salary_before: sum.call { |line| line.base.annual_salary }, salary_after: sum.call(&:salary),
      variable_pay: sum.call(&:variable_pay), rsu: sum.call(&:rsu), rsu_held: sum.call { |line| rsus_held[line.employee.id] }
    }
  end

  def line_json(line)
    money = ->(amount) { SalaryHistory.money(amount) }
    {
      employee_id: line.employee.id, full_name: line.employee.full_name, country: line.employee.country.name,
      department: line.job_title.department.name, score: line.rating_level.score, rated: line.rated, contractor: line.employee.contractor?, promoted: line.promoted?,
      half: line.share != 1, percent: line.percent.to_f, job_title: line.job_title.title, title_before: line.base.job_title.title,
      currency: line.base.currency, salary_before: money[line.base.annual_salary], salary_after: money[line.salary],
      variable_pay: money[line.variable_pay], rsu: money[line.rsu], rsu_held: money[rsus_held[line.employee.id]]
    }
  end
end
