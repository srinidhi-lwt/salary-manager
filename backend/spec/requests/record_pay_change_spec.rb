require "rails_helper"

RSpec.describe "Record pay change API", type: :request do
  let!(:meera) { create(:user, name: "Meera Iyer", email: "meera.iyer@acme.example", role: "HR Manager") }
  let(:operations) { create(:department, name: "Operations") }
  let(:associate) { create(:job_title, title: "Operations Associate", department: operations, level: 1) }
  let(:manager) { create(:job_title, title: "Operations Manager", department: operations, level: 2) }
  let(:head) { create(:job_title, title: "Operations Head", department: operations, level: 3) }
  let(:joined) { Date.current.beginning_of_month << 3 }
  let(:employee) { create(:employee, joined_on: joined) }
  let(:this_month) { Date.current.beginning_of_month }

  before do
    associate && head # all three Operations titles exist
    create(:salary_history, employee:, job_title: manager, annual_salary: 940_000, added_on: joined, recorded_by: meera)
  end

  def record(**body) = post("/api/employees/#{employee.id}/salary_changes", params: body, as: :json)

  it "adds a promotion line from the 1st of the month, exact to the cent, recorded by the signed-in HR user" do
    record(reason: "promotion", added_on: this_month.iso8601, annual_salary: 1_100_000.25, job_title_id: head.id)

    expect(response).to have_http_status(:created)
    expect(response.parsed_body["employee"]).to include("annual_salary" => 1_100_000.25, "job_title" => "Operations Head")
    expect(employee.salary_histories.last).to have_attributes(reason: "promotion", added_on: this_month, recorded_by: meera)
  end

  it "adds RSUs by hand: the salary, title and job stay, and what they hold adds up" do
    [ 100_000, 50_000.5 ].each { |rsus| record(reason: "rsu_grant", added_on: this_month.iso8601, rsu_amount: rsus, note: "Key project") }

    expect(response).to have_http_status(:created)
    expect(employee.salary_histories.chronological.last)
      .to have_attributes(reason: "rsu_grant", annual_salary: 940_000, job_title: manager, rsu_amount: 50_000.5, note: "Key project")
    get "/api/employees/#{employee.id}"
    body = response.parsed_body
    expect(body["pay_change"]).to include("rsus_held" => 150_000.5)
    # Pay was set on joining, not by the grants.
    expect(body["pay_change"]["base"]).to include("added_on" => joined.iso8601)
    expect(body["salary_history"].map { |line| line["is_current"] }).to eq([ true, false, false ])
  end

  it "gives variable pay by hand: the salary stays, and the last 12 months add up" do
    # One more line from over a year ago, which no longer counts.
    early = create(:employee, joined_on: joined << 24)
    create(:salary_history, employee: early, reason: "joining", job_title: manager, added_on: joined << 24, variable_pay_amount: 70_000)
    [ employee, early ].each do |someone|
      post "/api/employees/#{someone.id}/salary_changes", as: :json,
           params: { reason: "variable_pay", added_on: this_month.iso8601, variable_pay_amount: 40_000.5, rsu_amount: 9, annual_salary: 1, note: "Big launch" }
      expect(response).to have_http_status(:created)
      get "/api/employees/#{someone.id}"
      expect(response.parsed_body["pay_change"]).to include("variable_pay_last_year" => 40_000.5, "rsus_held" => 0)
    end

    expect(employee.salary_histories.chronological.last)
      .to have_attributes(reason: "variable_pay", annual_salary: 940_000, job_title: manager, variable_pay_amount: 40_000.5, rsu_amount: nil)
  end

  it "only ever gives a contractor a raise: no promotion, RSUs or variable pay, even when asked for directly" do
    employee.update!(employment_type: "contractor")
    get "/api/employees/#{employee.id}"
    expect(response.parsed_body["pay_change"]["reasons"]).to eq(%w[annual_raise correction])

    [ { reason: "promotion", annual_salary: 1_000_000, job_title_id: head.id }, { reason: "rsu_grant", rsu_amount: 1_000 },
      { reason: "variable_pay", variable_pay_amount: 1_000 } ].each do |change|
      record(added_on: this_month.iso8601, **change)
      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["field_errors"]).to eq("reason" => [ "Reason can't be this for a contractor: they only get raises" ])
    end
    expect(employee.salary_histories.count).to eq(1)

    record(reason: "annual_raise", added_on: this_month.iso8601, annual_salary: 1_000_000)
    expect(response).to have_http_status(:created)
  end

  it "refuses variable pay that is missing, not above 0, finer than a cent or ahead" do
    { nil => "is not a number", 0 => "must be greater than 0", 10.555 => "can have at most 2 decimals" }.each do |amount, problem|
      record(reason: "variable_pay", added_on: this_month.iso8601, variable_pay_amount: amount)
      expect(response.parsed_body["field_errors"]).to eq("variable_pay_amount" => [ "Variable pay amount #{problem}" ])
    end

    record(reason: "variable_pay", added_on: this_month.next_month.iso8601, variable_pay_amount: 1_000)
    expect(response.parsed_body["field_errors"]).to eq("added_on" => [ "Added on can't be ahead for RSUs or variable pay" ])
    expect(employee.salary_histories.count).to eq(1)
  end

  it "refuses RSUs that are missing, not above 0, finer than a cent, too large or ahead" do
    { nil => "is not a number", 0 => "must be greater than 0", 10.555 => "can have at most 2 decimals",
      10**12 => "must be less than 1000000000000" }.each do |rsus, problem|
      record(reason: "rsu_grant", added_on: this_month.iso8601, rsu_amount: rsus)
      expect(response.parsed_body["field_errors"]).to eq("rsu_amount" => [ "Rsu amount #{problem}" ])
    end

    record(reason: "rsu_grant", added_on: this_month.next_month.iso8601, rsu_amount: 1_000)
    expect(response.parsed_body["field_errors"]).to eq("added_on" => [ "Added on can't be ahead for RSUs or variable pay" ])
    expect(employee.salary_histories.count).to eq(1)
  end

  it "still counts a raise as corrected when RSUs and variable pay were given in between" do
    record(reason: "annual_raise", added_on: this_month.iso8601, annual_salary: 1_222_000)
    record(reason: "rsu_grant", added_on: this_month.iso8601, rsu_amount: 1_000)
    record(reason: "variable_pay", added_on: this_month.iso8601, variable_pay_amount: 1_000)
    record(reason: "correction", added_on: this_month.iso8601, annual_salary: 940_000, note: "Wrong employee")

    get "/api/employees/#{employee.id}"
    expect(response.parsed_body["pay_change"]["highest_by_month"]).to include(this_month.iso8601 => 1_222_000)
  end

  it "says a date is missing when it makes no sense, instead of failing" do
    [ "32/13/2026", "2026-13-32", "", [ "2026-12-01" ] ].each do |nonsense|
      record(reason: "annual_raise", added_on: nonsense, annual_salary: 1_000_000)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["field_errors"]).to include("added_on" => [ "Added on can't be blank" ])
    end
  end

  it "says a salary that isn't a number is missing" do
    [ "lots", "NaN", "Infinity", "", nil ].each do |nonsense|
      record(reason: "annual_raise", added_on: this_month.iso8601, annual_salary: nonsense)

      expect(response).to have_http_status(:unprocessable_content)
      expect(response.parsed_body["field_errors"]).to include("annual_salary" => [ "Annual salary is not a number" ])
    end
  end

  it "returns each problem under its field" do
    record(reason: "annual_raise", added_on: (this_month + 3).iso8601, annual_salary: 2_000_000)

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body["field_errors"]).to include(
      "added_on" => [ "Added on must be the 1st of a month" ],
      "annual_salary" => [ "Annual salary can be at most 30% more than the current salary: up to INR 1,222,000" ]
    )
    expect(employee.salary_histories.count).to eq(1)
  end

  it "tells the form what it can offer: reasons, months, and titles in the same department" do
    get "/api/employees/#{employee.id}"

    options = response.parsed_body["pay_change"]
    expect(options).to include("reasons" => %w[annual_raise promotion correction rsu_grant variable_pay], "rsus_held" => 0, "variable_pay_last_year" => 0,
                                "max_change_percent" => 30,
                               "current_job_title_id" => manager.id)
    expect(options["months"].first).to eq(this_month.months_since(3).iso8601)
    expect(options["months"].last).to eq(this_month.months_ago(2).iso8601)
    expect(options["highest_by_month"]).to include(this_month.iso8601 => 1_222_000)
    expect(options["base"]).to include("annual_salary" => 940_000, "job_title" => "Operations Manager", "upcoming" => false)
    expect(options["promotion_titles"]).to eq([ { "id" => head.id, "title" => "Operations Head" } ])
    expect(options["correction_titles"].map { |t| t["title"] }).to eq([ "Operations Associate", "Operations Manager", "Operations Head" ])
  end

  it "offers only a correction once a last working day is known" do
    employee.update_columns(last_working_day: Date.current + 30)

    get "/api/employees/#{employee.id}"

    expect(response.parsed_body["pay_change"]["reasons"]).to eq(%w[correction])
  end

  it "shows a change ahead of its month as upcoming; today's salary stays as it is" do
    record(reason: "annual_raise", added_on: this_month.next_month.iso8601, annual_salary: 1_000_000)
    expect(response).to have_http_status(:created)
    expect(response.parsed_body["employee"]).to include("annual_salary" => 940_000)

    get "/api/employees/#{employee.id}"

    lines = response.parsed_body["salary_history"].map { |l| l.slice("annual_salary", "is_current", "upcoming", "recorded_on") }
    expect(lines).to eq([
      { "annual_salary" => 940_000, "is_current" => true, "upcoming" => false, "recorded_on" => Date.current.iso8601 },
      { "annual_salary" => 1_000_000, "is_current" => false, "upcoming" => true, "recorded_on" => Date.current.iso8601 }
    ])
    expect(response.parsed_body["pay_change"]).to include("reasons" => %w[correction], "months" => [ this_month.next_month.iso8601 ])
    expect(response.parsed_body["pay_change"]["base"]).to include("annual_salary" => 1_000_000, "upcoming" => true)
  end

  it "says plainly when there is no such employee" do
    post "/api/employees/999999/salary_changes", params: { reason: "annual_raise" }, as: :json

    expect(response).to have_http_status(:not_found)
  end
end
