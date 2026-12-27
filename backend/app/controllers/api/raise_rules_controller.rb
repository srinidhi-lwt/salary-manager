module Api
  # GET /api/review_cycles/:review_cycle_id/raise_rules: the rules in force
  # with who set each one, every rule set applied (newest first), the
  # previous cycle's rules to start from, and the lists the page picks from.
  class RaiseRulesController < ApplicationController
    def index
      cycle = ReviewCycle.find(params[:review_cycle_id])
      batches = cycle.raise_rule_batches.newest_first.includes(:created_by, :lines).to_a

      render json: {
        review_cycle: ReviewCycleSerializer.new(cycle).as_json,
        rating_levels: RatingLevel.by_score.as_json(only: %i[id score out_of label], methods: :promotion_allowed?)
                                  .each { |level| level["promotion_allowed"] = level.delete("promotion_allowed?") },
        countries: Country.order(:name).as_json(only: %i[id name code currency]),
        departments: Department.order(:name).as_json(only: %i[id name]),
        rule_set: batches.any? ? in_force(batches) : nil,
        batches: batches.map do |batch|
          { **RuleSetSerializer.new(batch).as_json, id: batch.id, created_by: batch.created_by.name, created_at: batch.created_at.iso8601 }
        end,
        previous: previous_rule_set(cycle),
        rated: rated(cycle)
      }
    end

    private

    def in_force(batches)
      history = RuleHistory.new(batches)
      rules = RuleSetSerializer.new(batches.first).as_json
      rules[:default_added] = history.default
      rules[:countries].each { |rule| rule[:added] = history.country(rule[:country_id]) }
      rules[:overrides].zip(batches.first.lines.select(&:override?)) { |rule, line| rule[:added] = history.override(line) }
      rules
    end

    def previous_rule_set(cycle)
      earlier = ReviewCycle.where(starts_on: ...cycle.starts_on).newest_first.first or return
      batch = earlier.raise_rule_batches.newest_first.first or return

      { **RuleSetSerializer.new(batch).as_json, review_cycle: earlier.name }
    end

    # How many employees each rule is about, by country, department (from
    # their title today) and rating. Contractors are also counted apart, as
    # only a raise changes anything for them.
    def rated(cycle)
      CycleRoster.new(cycle).in_cycle.joins(current_salary: :job_title)
                 .group("employees.country_id", "job_titles.department_id", Arel.sql(CycleRoster::RATING_SQL))
                 .pluck("employees.country_id", "job_titles.department_id", Arel.sql(CycleRoster::RATING_SQL), Arel.sql("COUNT(*)"),
                        Arel.sql("COUNT(*) FILTER (WHERE employees.employment_type = 'contractor')"))
                 .map { |values| %i[country_id department_id rating_level_id people contractors].zip(values).to_h }
    end
  end
end
