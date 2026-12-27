require "rails_helper"

RSpec.describe "Review cycles", type: :request do
  before { ReferenceData.load! }

  it "lists cycles newest first, with employees rated, in the cycle, and rule sets applied" do
    old = create(:review_cycle, :published)
    current = create(:review_cycle)
    create(:performance_review, review_cycle: current)
    create(:raise_rule_batch, review_cycle: current)

    get "/api/review_cycles"

    expect(response.parsed_body["review_cycles"].map { |c| c.values_at("name", "status", "reviews", "in_cycle", "batches") }).to eq(
      [ [ current.name, "draft", 1, 1, 1 ], [ old.name, "published", 0, 1, 0 ] ]
    )
  end

  it "shows one cycle: who is in it, and who applied its rules" do
    cycle = create(:review_cycle)
    create(:employee, :with_salary)

    get "/api/review_cycles/#{cycle.id}"
    expect(response.parsed_body).to include("rules" => nil, "roster" => a_hash_including("in_cycle" => 1, "not_rated" => 1))

    create(:raise_rule_batch, review_cycle: cycle)
    get "/api/review_cycles/#{cycle.id}"
    expect(response.parsed_body["rules"]).to include("applied_by" => "Meera Iyer")
  end

  it "answers 404 for a cycle that doesn't exist" do
    get "/api/review_cycles/999"

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body["error"]).to eq("No review cycle with id 999")
  end
end
