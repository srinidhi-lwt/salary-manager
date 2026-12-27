require "rails_helper"

RSpec.describe "Raise rules", type: :request do
  before { ReferenceData.load! }

  let(:cycle) { create(:review_cycle, created_by: User.first) }
  let(:level) { RatingLevel.all.index_by(&:score) }
  let(:india) { Country.find_by!(code: "IN") }
  let(:engineering) { Department.find_by!(name: "Engineering") }
  let(:default) do
    { 6 => [ 5, nil ], 7 => [ 7, nil ], 8 => [ 10, 5 ], 9 => [ 14, 5 ], 10 => [ 18, 5 ] }.map do |score, (raise, promo)|
      { rating_level_id: level[score].id, raise_percent: raise, promotion_extra_percent: promo }
    end
  end
  let(:override) do
    { rating_level_ids: [ level[10].id ], country_ids: [ india.id ], department_ids: [ engineering.id ],
      raise_percent: 16, promotion_extra_percent: 6, rsu_amount: 300_000 }
  end

  def apply(cycle_id = cycle.id, overrides: [ override ], default: self.default, countries: [])
    post "/api/review_cycles/#{cycle_id}/raise_rule_batches", params: { default:, countries:, overrides: }, as: :json
  end

  it "applies a rule set: one batch, by the HR user, and no pay changes" do
    expect { apply }.to change(RaiseRuleBatch, :count).by(1).and change(RaiseRule, :count).by(240)

    expect(response).to have_http_status(:created)
    expect(response.parsed_body).to include("rules_changed" => 240)
    expect(RaiseRuleBatch.last.created_by).to eq(User.first)
    expect(SalaryHistory.count).to eq(0)
  end

  it "shows the rule set in force and every batch, newest first" do
    apply(overrides: [])
    apply

    get "/api/review_cycles/#{cycle.id}/raise_rules"

    body = response.parsed_body
    expect(body["rule_set"]["default"].map { |d| d["raise_percent"] }).to eq([ 5.0, 7.0, 10.0, 14.0, 18.0 ])
    expect(body["rule_set"]["overrides"].map { |e| e.except("added") })
      .to eq([ override.stringify_keys.merge("raise_percent" => 16.0, "promotion_extra_percent" => 6.0,
                                              "rsu_amount" => 300_000.0, "variable_pay_amount" => nil) ])
    expect(body["rule_set"]["default"].first).to include("rsu_amount" => nil, "variable_pay_amount" => nil)
    expect(body["batches"].map { |b| [ b["overrides"].size, b["created_by"] ] }).to eq([ [ 1, "Meera Iyer" ], [ 0, "Meera Iyer" ] ])
    expect(body["batches"].first).not_to have_key("rules_changed")
    expect(body["rating_levels"].map { |l| [ l["score"], l["promotion_allowed"] ] }).to include([ 9, true ], [ 7, false ])
  end

  it "says who added each rule override and set the default, from the Apply it first came in" do
    travel_to(Time.zone.parse("2026-12-01 10:00")) { apply(overrides: []) }
    travel_to(Time.zone.parse("2026-12-10 10:00")) { apply(overrides: [ override ]) }
    later = override.merge(country_ids: [ Country.find_by!(code: "DE").id ])
    travel_to(Time.zone.parse("2026-12-20 10:00")) do
      RaiseRuleSet.new(review_cycle: cycle, user: create(:user, name: "Arjun Rao", email: "arjun.rao@acme.example"), default:, overrides: [ later, override ]).save
    end

    get "/api/review_cycles/#{cycle.id}/raise_rules"

    rule_set = response.parsed_body["rule_set"]
    expect(rule_set["default_added"]).to eq("by" => "Meera Iyer", "at" => "2026-12-01T10:00:00+05:30")
    expect(rule_set["overrides"].map { |e| e["added"] }).to eq([
      { "by" => "Arjun Rao", "at" => "2026-12-20T10:00:00+05:30" },
      { "by" => "Meera Iyer", "at" => "2026-12-10T10:00:00+05:30" }
    ])
  end

  it "keeps what a country changes, and says who last changed that country" do
    india_nine = { country_id: india.id, rating_level_id: level[9].id, raise_percent: 16 }
    travel_to(Time.zone.parse("2026-12-01 10:00")) { apply(countries: [ india_nine ]) }
    travel_to(Time.zone.parse("2026-12-10 10:00")) { apply(countries: [ india_nine ], overrides: []) }

    get "/api/review_cycles/#{cycle.id}/raise_rules"

    expect(response.parsed_body["rule_set"]["countries"]).to eq([
      { "country_id" => india.id, "rating_level_id" => level[9].id, "raise_percent" => 16.0, "promotion_extra_percent" => nil,
        "added" => { "by" => "Meera Iyer", "at" => "2026-12-01T10:00:00+05:30" } }
    ])
    expect(response.parsed_body["rule_set"]["overrides"]).to eq([])
  end

  it "counts who each rule is about, with contractors apart: only a raise changes anything for them" do
    2.times { create(:performance_review, review_cycle: cycle, employee: create(:employee, :with_salary)) }
    create(:performance_review, review_cycle: cycle, employee: create(:employee, :with_salary, employment_type: "contractor"))

    get "/api/review_cycles/#{cycle.id}/raise_rules"

    expect(response.parsed_body["rated"]).to eq([
      { "country_id" => india.id, "department_id" => engineering.id, "rating_level_id" => level[9].id, "people" => 3, "contractors" => 1 }
    ])
  end

  it "offers the previous cycle's rule set to start from" do
    published = create(:review_cycle, :published, created_by: User.first)
    RaiseRuleBatch.create!(review_cycle: published, created_by: User.first).tap do |batch|
      RaiseRuleLine.create!(raise_rule_batch: batch, position: 1, kind: "default", rating_level_ids: [ level[9].id ],
                            country_ids: [], department_ids: [], raise_percent: 13, promotion_extra_percent: 5)
    end

    get "/api/review_cycles/#{cycle.id}/raise_rules"

    expect(response.parsed_body["rule_set"]).to be_nil
    expect(response.parsed_body["previous"]).to include("review_cycle" => "FY 2025–26")
    expect(response.parsed_body["previous"]["default"]).to eq([ { "rating_level_id" => level[9].id, "raise_percent" => 13.0, "promotion_extra_percent" => 5.0,
                                                               "rsu_amount" => nil, "variable_pay_amount" => nil } ])
  end

  it "says what is wrong, by default rating and by override" do
    apply(overrides: [ override.merge(country_ids: [], variable_pay_amount: 1_000) ], default: default.first(4))

    expect(response).to have_http_status(:unprocessable_content)
    body = response.parsed_body
    expect(body["field_errors"]["default"]).to eq("10" => [ "Raise percent can't be blank", "Promotion extra percent is needed for ratings 8 and above" ])
    expect(body["field_errors"]["overrides"]).to eq("0" => [ "RSU amount needs exactly one country, for its money",
                                                             "Variable pay amount needs exactly one country, for its money" ])
    expect(RaiseRuleBatch.count).to eq(0)
  end

  it "says what is missing when the rows aren't rules, instead of failing" do
    [ [ "x" ], "x", 5, nil ].each do |nonsense|
      post "/api/review_cycles/#{cycle.id}/raise_rule_batches", params: { default: nonsense, overrides: nonsense }, as: :json

      expect(response).to have_http_status(:unprocessable_content)
    end
  end

  it "refuses rules for a published cycle" do
    published = create(:review_cycle, :published, created_by: User.first)

    apply(published.id)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["errors"]).to eq([ "FY 2025–26 is already published: its rules can't change" ])
  end

  it "answers 404 for a cycle that doesn't exist" do
    get "/api/review_cycles/999/raise_rules"
    expect(response).to have_http_status(:not_found)
    apply(999)
    expect(response).to have_http_status(:not_found)
  end
end
