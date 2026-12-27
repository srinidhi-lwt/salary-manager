# Works out a draft cycle's raises and, on publish!, saves them: one pay line
# for each employee in the cycle (CycleRoster), dated the raise date. All of
# them or none.
#
# Each line comes from the employee's latest pay (the base) and the rule for
# their country, department and rating:
#   - the raise, plus what a promotion adds if they were promoted. Variable
#     pay and RSUs are the rule's amounts. Half of each for someone who
#     joined 6 to 12 months before the raise date;
#   - a contractor gets the raise only, never a promotion, RSUs or variable
#     pay, whatever the rule says;
#   - a promotion moves to the next title in the department;
#   - a 0% raise still adds a line, so the history shows the cycle covered
#     them.
# Someone whose raise can't be worked out is set aside with the reason, and
# everyone else goes ahead. Anything wrong with the cycle itself is in
# problems, and nothing is saved.
class CyclePublication
  Line = Struct.new(:employee, :rating_level, :promoted, :rated, :base, :rule, :share, :percent, :job_title,
                    keyword_init: true) do
    def promoted? = promoted
    def salary = (base.annual_salary * (100 + percent) / 100).round(2)
    def variable_pay = extra((rule.variable_pay_amount * share).round(2))
    def rsu = extra((rule.rsu_amount * share).round(2))

    def extra(amount) = amount.positive? && !employee.contractor? ? amount : nil
  end

  # Someone in the cycle who gets no line until HR has looked, and why.
  SetAside = Data.define(:employee, :reason)

  # The reasons, in the same words before and after publishing.
  def self.already_paid(line) = "Already has pay from #{line.added_on.strftime('%-d %b %Y')}"
  def self.at_the_top(line) = "Promoted, but already #{line.job_title.title}, the top title"

  attr_reader :problems

  def initialize(cycle:, user:)
    @cycle = cycle
    @user = user
    @problems = []
  end

  # Everyone in the cycle who gets a new line.
  def lines
    @lines ||= build_lines
  end

  def set_aside
    lines
    @set_aside
  end

  def ready?
    lines
    problems.empty?
  end

  # The cycle and its employees are locked, and the raises worked out again
  # inside: of two publishes at once only one adds lines, and a raise typed
  # by hand meanwhile waits, then follows this one.
  def publish!
    @cycle.with_lock do
      Employee.order(:id).lock.pluck(:id)
      @lines = nil
      @problems = []
      next false unless ready?

      lines.map { |line| row(line) }.each_slice(1_000) { |rows| SalaryHistory.insert_all!(rows) }
      @cycle.update!(status: "published")
    end
  end

  private

  def raise_on = @cycle.raise_effective_on

  def build_lines
    @set_aside = []
    return [] unless cycle_can_publish?

    people = CycleRoster.new(@cycle).in_cycle.includes(:country)
                       .select("employees.*", "performance_reviews.id AS review_id",
                               "performance_reviews.rating_level_id AS review_rating_level_id",
                               "#{CycleRoster::PROMOTED_SQL} AS review_promoted").to_a
    bases = latest_lines(people.map(&:id))
    rules = RaiseRule.current.where(review_cycle: @cycle)
                     .index_by { |r| [ r.country_id, r.department_id, r.rating_level_id ] }
    levels = RatingLevel.all.index_by(&:id)
    unrated = levels.values.find { |level| level.score == CycleRoster::DEFAULT_SCORE }
    @titles = JobTitle.all.index_by { |title| [ title.department_id, title.level ] }

    people.filter_map do |employee|
      rated = !employee["review_id"].nil?
      level = rated ? levels.fetch(employee["review_rating_level_id"]) : unrated
      promoted = employee["review_promoted"]
      line_for(employee, level, promoted, rated, bases[employee.id], rules)
    end
  end

  def cycle_can_publish?
    @problems << "#{@cycle.name} is already published" unless @cycle.draft?
    @problems << "Apply rules for #{@cycle.name} first" if @cycle.draft? && !@cycle.raise_rule_batches.exists?
    # Oldest first: each cycle's raise builds on the one before.
    older = ReviewCycle.draft.where(starts_on: ...@cycle.starts_on).order(:starts_on).pluck(:name)
    @problems << "Publish #{older.to_sentence} first: cycles are published oldest first" if older.any?
    @problems.empty?
  end

  def latest_lines(employee_ids)
    SalaryHistory.where(employee_id: employee_ids).includes(job_title: :department).chronological
                 .group_by(&:employee_id).transform_values(&:last)
  end

  def line_for(employee, level, promoted, rated, base, rules)
    return set_aside_for(employee, "Has no pay recorded") unless base
    return set_aside_for(employee, self.class.already_paid(base)) if base.added_on >= raise_on

    department = base.job_title.department
    rule = rules[[ employee.country_id, department.id, level.id ]]
    unless rule
      return problem("No rule for #{employee.country.name} · #{department.name} · rating #{level.score}")
    end

    share = employee.joined_on > raise_on.prev_year ? BigDecimal("0.5") : 1
    percent = (rule.raise_percent + (promoted ? rule.promotion_extra_percent.to_d : 0)) * share

    job_title = base.job_title
    if promoted
      job_title = @titles[[ department.id, base.job_title.level + 1 ]]
      return set_aside_for(employee, self.class.at_the_top(base)) unless job_title
    end

    Line.new(employee:, rating_level: level, promoted:, rated:, base:, rule:, share:, percent:, job_title:)
  end

  def problem(message)
    @problems << message unless @problems.include?(message)
    nil
  end

  def set_aside_for(employee, reason)
    @set_aside << SetAside.new(employee:, reason:)
    nil
  end

  def row(line)
    {
      employee_id: line.employee.id, country_id: line.employee.country_id, job_title_id: line.job_title.id,
      annual_salary: line.salary, currency: line.base.currency, added_on: raise_on,
      reason: line.promoted? ? "promotion" : "annual_raise", review_cycle_id: @cycle.id, recorded_by_id: @user.id,
      variable_pay_amount: line.variable_pay, rsu_amount: line.rsu, created_at: Time.current
    }
  end
end
