module SampleData
  # The rules behind each published cycle's raises, as if HR had applied them
  # two weeks before the year ended: the default for each rating, and an
  # override per country for what the top rating got on top.
  class PastRuleSets
    # cycles: the rows SampleData::Generator makes.
    def initialize(cycles)
      @cycles = cycles
    end

    # [batches, lines, rules], as rows to insert.
    def build
      levels = RatingLevel.by_score.to_a
      countries = Country.order(:id).to_a
      tiles = countries.map(&:id).product(Department.order(:id).pluck(:id))
      batches = []
      rule_lines = []
      rules = []
      @cycles.select { |c| c[:status] == "published" }.each do |cycle|
        applied_at = (cycle[:ends_on] - 14).in_time_zone.change(hour: 10)
        batch_id = batches.size + 1
        batches << { id: batch_id, review_cycle_id: cycle[:id], created_by_id: cycle[:created_by_id], created_at: applied_at }
        levels.each.with_index(1) do |level, position|
          line_id = rule_lines.size + 1
          promo = level.promotion_allowed? ? PROMOTION_EXTRA_PERCENT : nil
          percents = { raise_percent: PAST_RAISE_PERCENT.fetch(level.score), promotion_extra_percent: promo }
          rule_lines << { id: line_id, raise_rule_batch_id: batch_id, position:, kind: "default",
                          rating_level_ids: [ level.id ], country_ids: [], department_ids: [], **percents,
                          rsu_amount: nil, variable_pay_amount: nil, created_at: applied_at }
          top = level.score == VARIABLE_PAY_RATING
          tiles.each do |country_id, department_id|
            rules << { review_cycle_id: cycle[:id], country_id:, department_id:, rating_level_id: level.id, **percents,
                       rsu_amount: 0, variable_pay_amount: 0, raise_rule_batch_id: batch_id, raise_rule_line_id: line_id,
                       created_at: applied_at, top: }
          end
        end
        top_id = levels.find { |l| l.score == VARIABLE_PAY_RATING }.id
        countries.each.with_index(levels.size + 1) do |country, position|
          line_id = rule_lines.size + 1
          amount = PAST_VARIABLE_PAY.fetch(country.code)
          rsu = PAST_RSU.fetch(country.code)
          rule_lines << { id: line_id, raise_rule_batch_id: batch_id, position:, kind: "override",
                          rating_level_ids: [ top_id ], country_ids: [ country.id ], department_ids: [],
                          raise_percent: nil, promotion_extra_percent: nil, rsu_amount: rsu,
                          variable_pay_amount: amount, created_at: applied_at }
          rules.each do |rule|
            next unless rule[:top] && rule[:raise_rule_batch_id] == batch_id && rule[:country_id] == country.id

            rule.merge!(variable_pay_amount: amount, rsu_amount: rsu, raise_rule_line_id: line_id)
          end
        end
      end
      [ batches, rule_lines, rules.each { |rule| rule.delete(:top) } ]
    end
  end
end
