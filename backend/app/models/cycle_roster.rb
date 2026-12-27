# Who a cycle's raises go to. It looks at full-time employees who were rated
# in the cycle or work here on the raise date. All of them are in it except:
#   on_notice: leaving within NOTICE_DAYS after the raise date
#   too_new:   joined less than SETTLED_MONTHS before it
# Without a rating from their manager, an employee counts as DEFAULT_SCORE and
# not promoted. Contractors aren't in cycles.
#
# Whoever got a pay line from the cycle stays in it, whatever their dates say
# later, so a published cycle shows the same employees as on the day.
class CycleRoster
  NOTICE_DAYS = 60
  SETTLED_MONTHS = 6
  DEFAULT_SCORE = 6

  SCORE_SQL = "COALESCE(rating_levels.score, #{DEFAULT_SCORE})".freeze
  RATING_SQL = "COALESCE(performance_reviews.rating_level_id, " \
               "(SELECT id FROM rating_levels WHERE score = #{DEFAULT_SCORE}))".freeze

  def initialize(cycle)
    @cycle = cycle
  end

  # Everyone the cycle looks at, with their review and its rating joined in.
  def everyone
    Employee.where(employment_type: "full_time")
            .joins(sql("LEFT JOIN performance_reviews ON performance_reviews.employee_id = employees.id " \
                       "AND performance_reviews.review_cycle_id = :cycle"))
            .joins("LEFT JOIN rating_levels ON rating_levels.id = performance_reviews.rating_level_id")
            .where(sql("performance_reviews.id IS NOT NULL OR #{HAS_A_LINE} OR " \
                       "(employees.joined_on <= :raise_on AND COALESCE(employees.last_working_day, :raise_on) >= :raise_on)"))
  end

  def in_cycle = everyone.where(Arel.sql(place_sql).eq("in_cycle"))

  # The counts for the cycle's page.
  def summary
    rows = place_rows
    members = rows.select { |row| row.place == "in_cycle" }
    {
      rated: rows.count(&:rated),
      in_cycle: members.size,
      not_rated: members.count { |row| !row.rated },
      default_score: DEFAULT_SCORE,
      promoted: members.count(&:promoted),
      left_out: %w[on_notice too_new].index_with { |place| rows.count { |row| row.place == place } },
      contractors: working_contractors,
      joined_before: raise_on.months_ago(SETTLED_MONTHS),
      notice_days: NOTICE_DAYS,
      by_country: by_score(members, :country_id),
      by_department: by_score(members, :department_id)
    }
  end

  private

  HAS_A_LINE = "EXISTS (SELECT 1 FROM salary_histories line WHERE line.employee_id = employees.id AND line.review_cycle_id = :cycle)".freeze
  Row = Data.define(:place, :country_id, :department_id, :score, :promoted, :rated)
  private_constant :HAS_A_LINE, :Row

  attr_reader :cycle

  def raise_on = cycle.raise_effective_on

  def sql(text)
    Employee.sanitize_sql([ text, { cycle: cycle.id, raise_on:, notice_ends: raise_on + NOTICE_DAYS, settled_by: raise_on.months_ago(SETTLED_MONTHS) } ])
  end

  def place_sql
    sql(<<~SQL.squish)
      CASE
        WHEN #{HAS_A_LINE} THEN 'in_cycle'
        WHEN employees.last_working_day < :notice_ends THEN 'on_notice'
        WHEN employees.joined_on > :settled_by THEN 'too_new'
        ELSE 'in_cycle'
      END
    SQL
  end

  def place_rows
    everyone.joins(current_salary: :job_title)
            .pluck(Arel.sql(place_sql), "employees.country_id", "job_titles.department_id", Arel.sql(SCORE_SQL),
                   "performance_reviews.promoted", Arel.sql("performance_reviews.id IS NOT NULL"))
            .map { |place, country_id, department_id, score, promoted, rated| Row.new(place:, country_id:, department_id:, score:, promoted:, rated:) }
  end

  def by_score(rows, key)
    rows.group_by(&key).map { |id, group| { key => id, people: group.size, by_score: group.map(&:score).tally } }
  end

  def working_contractors = Employee.where(employment_type: "contractor", joined_on: ..raise_on).active(raise_on).count
end
