require "rails_helper"

RSpec.describe EmployeeSearch do
  let(:today) { Date.new(2026, 12, 18) }
  let(:india) { create(:country, code: "IN", name: "India", currency: "INR") }
  let(:us) { create(:country, code: "US", name: "United States", currency: "USD") }
  let(:engineering) { create(:department, name: "Engineering") }
  let(:sales) { create(:department, name: "Sales") }
  let(:engineer) { create(:job_title, title: "Software Engineer", department: engineering, level: 1) }
  let(:lead) { create(:job_title, title: "Lead Engineer", department: engineering, level: 3) }
  let(:sales_exec) { create(:job_title, title: "Sales Executive", department: sales, level: 1) }

  def employee(name, country: india, title: engineer, salary: 1_000_000, joined: Date.new(2020, 1, 1), **attrs)
    create(:employee, :with_salary, full_name: name, email: "#{name.parameterize(separator: ".")}@acme.example",
                                    country:, job_title: title, annual_salary: salary, joined_on: joined, **attrs)
  end

  def names(params = {})
    described_class.new(params, today:).call.employees.map(&:full_name)
  end

  describe "status" do
    before do
      employee("Ananya Rao")
      employee("Arjun Sharma", last_working_day: Date.new(2025, 10, 31))
      employee("Asha Nair", last_working_day: Date.new(2027, 1, 31))
    end

    it "shows only active employees by default, including those serving their notice" do
      expect(names).to eq([ "Ananya Rao", "Asha Nair" ])
    end

    it "can show only employees on notice" do
      expect(names(status: "on_notice")).to eq([ "Asha Nair" ])
    end

    it "can show employees who left, or everyone" do
      expect(names(status: "left")).to eq([ "Arjun Sharma" ])
      expect(names(status: "all")).to eq([ "Ananya Rao", "Arjun Sharma", "Asha Nair" ])
    end
  end

  describe "search" do
    let!(:ananya) { employee("Ananya Rao") }

    before { employee("Rohan Mehta") }

    it "matches any part of the name or email, ignoring capitals" do
      expect(names(q: "RAO")).to eq([ "Ananya Rao" ])
      expect(names(q: "rohan.me")).to eq([ "Rohan Mehta" ])
    end

    it "finds one employee by employee code or by its number" do
      expect(names(q: ananya.code.downcase)).to eq([ "Ananya Rao" ])
      expect(names(q: ananya.id.to_s)).to eq([ "Ananya Rao" ])
    end

    it "treats % and _ as plain characters" do
      expect(names(q: "%")).to be_empty
    end
  end

  describe "filters" do
    before do
      employee("Ananya Rao", title: lead)
      employee("James Carter", country: us, title: sales_exec, salary: 98_000)
      employee("Priya Nair", employment_type: "contractor")
    end

    it "filters by one or more countries, by code" do
      expect(names(country: "US")).to eq([ "James Carter" ])
      expect(names(country: "IN,US").size).to eq(3)
    end

    it "filters by department and job title from the current salary line" do
      expect(names(department: sales.id.to_s)).to eq([ "James Carter" ])
      expect(names(job_title: [ lead.id.to_s ])).to eq([ "Ananya Rao" ])
    end

    it "finds employees who hold RSUs today, not ones still to come, each once" do
      cycle = create(:review_cycle)
      give = lambda do |name, on, **extra|
        someone = Employee.find_by!(full_name: name)
        create(:salary_history, employee: someone, job_title: someone.current_salary.job_title, added_on: on, reason: "rsu_grant", rsu_amount: 1_000, **extra)
      end
      give.("Ananya Rao", today, reason: "annual_raise", review_cycle: cycle)
      give.("Ananya Rao", today)
      give.("James Carter", today + 1)

      expect(names(rsus: "yes")).to eq([ "Ananya Rao" ])
      expect(names(rsus: "yes", country: "US")).to be_empty
      expect(names(rsus: "maybe").size).to eq(3)
    end

    it "combines filters" do
      expect(names(country: "IN", department: engineering.id.to_s, employment_type: "full_time")).to eq([ "Ananya Rao" ])
    end
  end

  describe "years at ACME" do
    before do
      employee("New Joiner", joined: Date.new(2026, 6, 1))
      employee("Five Years", joined: Date.new(2021, 12, 18))
      employee("Ten Years", joined: Date.new(2016, 1, 4))
      employee("Left After Two", joined: Date.new(2015, 1, 1), last_working_day: Date.new(2017, 1, 1))
    end

    it "finds employees under a year, or at least N years, counted to today" do
      expect(names(tenure: "under_1")).to eq([ "New Joiner" ])
      expect(names(tenure: "5")).to eq([ "Five Years", "Ten Years" ])
      expect(names(tenure: "10")).to eq([ "Ten Years" ])
    end

    it "counts someone serving their notice only up to today" do
      employee("Leaving Soon", joined: Date.new(2026, 1, 1), last_working_day: Date.new(2027, 2, 1))

      expect(names(tenure: "under_1")).to include("Leaving Soon")
      expect(names(tenure: "1")).not_to include("Leaving Soon")
    end

    it "counts employees who left only up to their exit date" do
      expect(names(status: "left", tenure: "3")).to be_empty
      expect(names(status: "left", tenure: "1")).to eq([ "Left After Two" ])
    end
  end

  describe "sorting" do
    before do
      employee("Bea", salary: 3_000_000, joined: Date.new(2018, 1, 1))
      employee("Amit", salary: 1_000_000, joined: Date.new(2022, 1, 1))
      employee("Cole", country: us, salary: 500_000, joined: Date.new(2020, 1, 1))
    end

    it "sorts by name by default, and by joining date" do
      expect(names).to eq(%w[Amit Bea Cole])
      expect(names(sort: "joined", dir: "desc")).to eq(%w[Amit Cole Bea])
    end

    it "sorts by salary only when exactly one country is chosen" do
      expect(names(country: "IN", sort: "salary", dir: "desc")).to eq(%w[Bea Amit])
      expect(names(sort: "salary", dir: "desc")).to eq(%w[Cole Bea Amit])
    end
  end

  describe "pages" do
    before { 3.times { |i| employee("Employee #{i}") } }
  end
end
