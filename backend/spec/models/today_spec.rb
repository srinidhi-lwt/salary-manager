require "rails_helper"

# "Today" is India's date everywhere: in the app and in the database view of
# today's salaries. A raise dated 1 Jan starts at midnight in India, which is
# 18:30 the evening before in UTC.
RSpec.describe "Today" do
  let(:employee) { create(:employee, :with_salary, annual_salary: 1_000_000) }

  before do
    create(:salary_history, employee:, job_title: employee.job_title, annual_salary: 1_100_000,
                            added_on: Date.new(2027, 1, 1), reason: "annual_raise")
  end

  def pay_today = CurrentSalary.find_by!(employee:).annual_salary

  it "changes at midnight in India, in the app and in the database together" do
    travel_to Time.utc(2026, 12, 31, 18, 29, 59)
    expect([ Date.current, pay_today ]).to eq([ Date.new(2026, 12, 31), 1_000_000 ])

    travel_to Time.utc(2026, 12, 31, 18, 30)
    expect([ Date.current, pay_today ]).to eq([ Date.new(2027, 1, 1), 1_100_000 ])
  end
end
