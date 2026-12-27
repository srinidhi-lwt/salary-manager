module Api
  class ReviewCyclesController < ApplicationController
    # GET /api/review_cycles: every cycle, newest first, with its counts.
    def index
      reviews = PerformanceReview.group(:review_cycle_id).count
      batches = RaiseRuleBatch.group(:review_cycle_id).count

      render json: {
        years_to_create: ReviewCycle.years_to_create,
        review_cycles: ReviewCycle.newest_first.map do |cycle|
          { **ReviewCycleSerializer.new(cycle).as_json, reviews: reviews.fetch(cycle.id, 0),
            in_cycle: CycleRoster.new(cycle).in_cycle.count, batches: batches.fetch(cycle.id, 0) }
        end
      }
    end

    # GET /api/review_cycles/:id: who is in it, and who is left out and why.
    def show
      cycle = ReviewCycle.find(params[:id])
      latest = cycle.raise_rule_batches.newest_first.includes(:created_by).first

      render json: {
        review_cycle: ReviewCycleSerializer.new(cycle).as_json,
        roster: CycleRoster.new(cycle).summary,
        rules: latest && { applied_by: latest.created_by.name, applied_at: latest.created_at.iso8601 },
        rating_levels: RatingLevel.by_score.as_json(only: %i[id score label]),
        countries: Country.order(:name).as_json(only: %i[id name]),
        departments: Department.order(:name).as_json(only: %i[id name])
      }
    end

    # POST /api/review_cycles { start_year }: a draft cycle, with its ratings.
    def create
      start_year = Integer(params[:start_year].to_s, 10, exception: false)
      unless ReviewCycle.years_to_create.include?(start_year)
        first = ReviewCycle.name_for(ReviewCycle::FIRST_YEAR)
        return render json: { errors: [ "Pick a year from #{first} to next year, one without a cycle" ] }, status: :unprocessable_content
      end

      cycle = ReviewCycle.for_year(start_year, created_by: current_user)
      ratings = ReviewCycle.transaction do
        cycle.save!
        PerformanceRatingsFile.new.load_into!(cycle)
      end
      render json: { review_cycle: ReviewCycleSerializer.new(cycle).as_json, ratings: }, status: :created
    end
  end
end
