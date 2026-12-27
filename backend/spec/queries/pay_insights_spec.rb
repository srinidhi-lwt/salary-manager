require "rails_helper"

RSpec.describe PayInsights do
  let(:today) { Date.new(2026, 12, 25) }
  let(:india) { create(:country) }
  let(:engineer) { create(:job_title) }
  let(:lead) { create(:job_title, title: "Lead Engineer", level: 3) }
  let(:sales) { create(:job_title, title: "Sales Executive", department: create(:department, name: "Sales")) }
  let(:insights) { described_class.new(india, today:) }

  def employee(salary, title: engineer, joined: Date.new(2024, 1, 10), country: india, **rest)
    create(:employee, country:, joined_on: joined, **rest).tap do |employee|
      create(:salary_history, employee:, job_title: title, annual_salary: salary, added_on: joined)
    end
  end

  it "counts everyone working there today, with the lowest and highest pay" do
    employee(1_000_000)
    employee(1_200_000, employment_type: "contractor")
    employee(2_000_000.5, title: lead, last_working_day: today) # on notice: still here
    employee(9_000_000, last_working_day: today - 1)            # left yesterday
    employee(150_000, country: create(:country, code: "US", name: "United States", currency: "USD"))

    expect(insights.totals).to eq(employees: 3, lowest: 1_000_000, highest: 2_000_000.5)
  end

  it "gives each job's employees and average pay, in promotion order within its department" do
    employee(3_000_000, title: lead)
    employee(1_000_000)
    employee(1_100_000)
    employee(1_800_000)
    employee(800_000, title: sales)

    rows = insights.by_job
    expect(rows.map { |r| r[:title] }).to eq([ "Software Engineer", "Lead Engineer", "Sales Executive" ])
    expect(rows.first).to include(employees: 3, average: 1_300_000, lowest: 1_000_000, highest: 1_800_000)
  end

  it "gives each department's average and total, the one that costs the most first" do
    employee(1_000_000)
    employee(900_000, title: sales)
    employee(700_000, title: sales)

    expect(insights.by_department.map { |r| r.except(:id) }).to eq(
      [ { name: "Sales", employees: 2, average: 800_000, total: 1_600_000 }, { name: "Engineering", employees: 1, average: 1_000_000, total: 1_000_000 } ]
    )
  end

  it "groups pay by completed years, moving up on the day itself" do
    employee(500_000, joined: today - 10)
    employee(600_000, joined: Date.new(2025, 12, 26)) # a day short of a year
    employee(900_000, joined: Date.new(2025, 12, 25)) # a year today
    employee(2_000_000, joined: Date.new(2016, 12, 25))

    expect(insights.by_years.map(&:values)).to eq(
      [ [ "Under 1", 2, 550_000 ], [ "1 to 3", 1, 900_000 ], [ "3 to 5", 0, nil ], [ "5 to 10", 0, nil ], [ "10 or more", 1, 2_000_000 ] ]
    )
  end

  it "copes with a country where no one works" do
    expect(insights.as_json).to include(by_job: [], by_department: [])
    expect(insights.totals).to eq(employees: 0, lowest: nil, highest: nil)
  end
end
