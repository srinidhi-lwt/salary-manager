module Api
  # POST /api/review_cycles/:review_cycle_id/raise_rule_batches applies a
  # whole rule set to a draft cycle (see RaiseRuleSet):
  #   default:   [{ rating_level_id, raise_percent, promotion_extra_percent }]
  #   countries: [{ country_id, rating_level_id, raise_percent, promotion_extra_percent }]
  #   overrides: [{ rating_level_ids, country_ids, department_ids, raise_percent, promotion_extra_percent,
  #                 rsu_amount, variable_pay_amount }]
  class RaiseRuleBatchesController < ApplicationController
    PERCENTS = RaiseRuleLine::PERCENTS

    def create
      set = RaiseRuleSet.new(
        review_cycle: ReviewCycle.find(params[:review_cycle_id]), user: current_user,
        default: rows(:default, :rating_level_id, *PERCENTS),
        countries: rows(:countries, :country_id, :rating_level_id, *PERCENTS),
        overrides: rows(:overrides, *RaiseRuleLine::VALUES, rating_level_ids: [], country_ids: [], department_ids: [])
      )

      if set.save
        render json: { batch_id: set.result.batch.id, rules_changed: set.result.rules_changed }, status: :created
      else
        render json: { errors: set.full_messages, field_errors: set.errors }, status: :unprocessable_content
      end
    end

    private

    # Anything in the list that isn't a row is left out.
    def rows(key, *fields)
      Array(params[key]).grep(ActionController::Parameters).map { |row| row.permit(*fields).to_h.symbolize_keys }
    end
  end
end
