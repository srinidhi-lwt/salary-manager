# What a published cycle gave, read back from the pay lines it saved and never
# worked out again. It has the same shape as CyclePublication, so the screen
# shows a cycle the same way before and after publishing.
class PublishedCycle
  Line = Struct.new(:employee, :rating_level, :rated, :base, :share, :saved, keyword_init: true) do
    def promoted? = saved.reason == "promotion"
    def job_title = saved.job_title
    def salary = saved.annual_salary
    def variable_pay = saved.variable_pay_amount
    def rsu = saved.rsu_amount
    def percent = ((salary / base.annual_salary - 1) * 100).round(2)
  end

  def initialize(cycle)
    @cycle = cycle
  end

  def problems = []

  def lines
    @lines ||= build_lines
  end

  # Everyone in the cycle without a line, and why.
  def set_aside
    @set_aside ||= without_a_line.filter_map do |employee, base|
      reason = set_aside_reason(employee, base)
      CyclePublication::SetAside.new(employee:, reason:) if reason
    end
  end

  # Who published it and when: the person who recorded its lines.
  def published_by = saved_lines.first&.recorded_by&.name
  def published_at = saved_lines.first&.created_at

  private

  def saved_lines
    @saved_lines ||= SalaryHistory.where(review_cycle: @cycle)
                                  .includes(:recorded_by, employee: :country, job_title: :department).order(:id).to_a
  end

  # [employee, the line they had when the cycle was published].
  def without_a_line
    people = CycleRoster.new(@cycle).in_cycle.where.not(id: saved_lines.map(&:employee_id))
                       .select("employees.*", "performance_reviews.promoted AS review_promoted").includes(:country).to_a
    had = SalaryHistory.where(employee_id: people.map(&:id))
    # Pay recorded since publishing says nothing about how it went.
    had = had.where(id: ...saved_lines.first.id) if saved_lines.any?
    bases = had.includes(job_title: :department).chronological.group_by(&:employee_id).transform_values(&:last)
    people.map { |employee| [ employee, bases[employee.id] ] }
  end

  def set_aside_reason(employee, base)
    return "Has no pay recorded" unless base
    return CyclePublication.already_paid(base) if base.added_on >= @cycle.raise_effective_on

    top = JobTitle.where(department_id: base.job_title.department_id).maximum(:level)
    CyclePublication.at_the_top(base) if employee["review_promoted"] && base.job_title.level == top
  end

  def build_lines
    histories = SalaryHistory.where(employee_id: saved_lines.map(&:employee_id)).chronological.group_by(&:employee_id)
    reviews = PerformanceReview.where(review_cycle: @cycle).includes(:rating_level).index_by(&:employee_id)
    unrated = RatingLevel.find_by!(score: CycleRoster::DEFAULT_SCORE)
    half_after = @cycle.raise_effective_on.prev_year

    saved_lines.filter_map do |saved|
      history = histories.fetch(saved.employee_id)
      at = history.index { |line| line.id == saved.id }
      next unless at&.positive?

      review = reviews[saved.employee_id]
      Line.new(employee: saved.employee, rating_level: review&.rating_level || unrated, rated: !review.nil?,
               base: history[at - 1], share: saved.employee.joined_on > half_after ? BigDecimal("0.5") : 1, saved:)
    end
  end
end
