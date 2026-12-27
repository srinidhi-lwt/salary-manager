# Sample employees with a full pay history, a cycle for every April-to-March
# year and their ratings in it. The same seed and date always give the same
# employees and numbers, so everyone tries the app with the same data.
module SampleData
  NAMES_DIR = Rails.root.join("db/seed_data")

  # Share of employees per country and department (out of 100).
  COUNTRY_WEIGHTS = { "IN" => 42, "US" => 23, "GB" => 12, "DE" => 10, "CA" => 7, "SG" => 6 }.freeze
  DEPARTMENT_WEIGHTS = {
    "Engineering" => 40, "Sales" => 15, "Operations" => 11, "Product" => 8,
    "Marketing" => 8, "Finance" => 7, "Design" => 6, "HR" => 5
  }.freeze
  # Most people join at the first levels; few join as directors or heads.
  STARTING_LEVEL_WEIGHTS = { 1 => 60, 2 => 25, 3 => 10, 4 => 4, 5 => 1 }.freeze

  # Typical yearly salary at level 1, in local currency.
  LEVEL_ONE_SALARY = {
    "IN" => 800_000, "US" => 95_000, "GB" => 48_000, "DE" => 55_000, "CA" => 70_000, "SG" => 65_000
  }.freeze
  LEVEL_MULTIPLIER = { 1 => 1.0, 2 => 1.45, 3 => 2.0, 4 => 2.7, 5 => 3.6 }.freeze
  DEPARTMENT_FACTOR = {
    "Engineering" => 1.0, "Product" => 1.05, "Design" => 0.92, "Sales" => 0.85,
    "Marketing" => 0.85, "Operations" => 0.75, "HR" => 0.8, "Finance" => 0.9
  }.freeze
  ROUND_TO = Hash.new(1_000).merge("IN" => 10_000).freeze

  FIRST_HIRING_YEAR = 2012
  CONTRACTOR_SHARE = 0.12
  EXIT_SHARE = 0.12
  PROMOTION_CHANCE = 0.22
  YEARS_BETWEEN_PROMOTIONS = 2
  EXTRA_RAISE_CHANCE = 0.03
  CORRECTION_CHANCE = 0.01
  EXTRA_RAISE_NOTES = [
    "Matched a competing offer",
    "Brought in line with peers in the same role",
    "Retention: critical to a key project",
    "Market rate for the role went up"
  ].freeze

  # Ratings, as Performance management sends them. Only people rated 8 or
  # more can be promoted.
  RATING_WEIGHTS = { 6 => 12, 7 => 23, 8 => 38, 9 => 20, 10 => 7 }.freeze
  PROMOTED_RATING_WEIGHTS = { 8 => 45, 9 => 38, 10 => 17 }.freeze
  # What past cycles gave for each rating; a promotion adds 5 more.
  PAST_RAISE_PERCENT = { 6 => 5, 7 => 7, 8 => 10, 9 => 14, 10 => 18 }.freeze
  PROMOTION_EXTRA_PERCENT = 5
  # And what the top rating got on top, in each country's money.
  VARIABLE_PAY_RATING = 10
  PAST_VARIABLE_PAY = { "IN" => 500_000, "US" => 8_000, "GB" => 6_000, "DE" => 7_000, "CA" => 10_000,
                        "SG" => 10_000 }.freeze
  PAST_RSU = { "IN" => 200_000, "US" => 10_000, "GB" => 7_000, "DE" => 8_000, "CA" => 12_000, "SG" => 12_000 }.freeze
  BATCH_SIZE = 5_000
  # Cycles are kept from FY 2021–22. Raises before that stay in the pay
  # history as plain annual raises.
  CYCLES_FROM = 2021

  # The default past cycles used, as a rule set's default rows (for
  # RaiseRuleSet): raise and promotion % per rating.
  def self.past_default
    RatingLevel.by_score.map do |level|
      { rating_level_id: level.id, raise_percent: PAST_RAISE_PERCENT.fetch(level.score),
        promotion_extra_percent: level.promotion_allowed? ? PROMOTION_EXTRA_PERCENT : nil }
    end
  end

  # The overrides past cycles used: variable pay and RSUs for the top rating,
  # one per country (for RaiseRuleSet).
  def self.past_overrides
    top = RatingLevel.find_by!(score: VARIABLE_PAY_RATING)
    Country.order(:id).map do |country|
      { rating_level_ids: [ top.id ], country_ids: [ country.id ], department_ids: [],
        variable_pay_amount: PAST_VARIABLE_PAY.fetch(country.code), rsu_amount: PAST_RSU.fetch(country.code) }
    end
  end

  # people:      a fixed list (PlayPeople::LIST) instead of random employees.
  # cycles_from: keep only the cycles starting in this year or later.
  # cycles:      false for employees with their joining pay and nothing else.
  def self.generate!(count: 10_000, as_of: Date.current, seed: 42, people: nil, cycles_from: nil, cycles: true)
    Generator.new(count: people&.size || count, as_of:, random: Random.new(seed), people:, cycles_from:, cycles:).write!
  end
end
