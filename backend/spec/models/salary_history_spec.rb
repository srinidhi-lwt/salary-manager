require "rails_helper"

RSpec.describe SalaryHistory do
  it "is valid with the factory defaults" do
    expect(build(:salary_history)).to be_valid
  end

  it "needs a positive yearly salary, exact to 2 decimals at most" do
    expect(build(:salary_history, annual_salary: 0)).not_to be_valid
    expect(build(:salary_history, annual_salary: 1500.555)).not_to be_valid
    expect(build(:salary_history, annual_salary: 1500.55)).to be_valid
  end

  it "only accepts the four reasons" do
    expect(build(:salary_history, reason: "bonus")).not_to be_valid
  end

  it "needs a note for a correction" do
    line = build(:salary_history, reason: "correction", note: "")

    expect(line).not_to be_valid
    expect(line.errors[:note]).to include("is needed for a correction")
    expect(build(:salary_history, reason: "correction", note: "A zero was missing")).to be_valid
  end

  describe "only ever added" do
    let(:line) { create(:salary_history) }

    it "refuses any change after saving" do
      expect { line.update(annual_salary: 9_999_999) }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect(line.reload.annual_salary).to eq(1_200_000)
    end

    it "cannot be deleted" do
      expect { line.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect(described_class.exists?(line.id)).to be(true)
    end
  end

  describe "today's salary" do
    let(:employee) { create(:employee) }
    let(:title) { create(:job_title) }

    def add(added_on, salary)
      create(:salary_history, employee:, job_title: title, added_on:, annual_salary: salary)
    end

    it "is the person's latest line, worked out rather than stored" do
      add(Date.new(2022, 4, 1), 1_000_000)
      latest = add(Date.new(2023, 4, 1), 1_100_000)

      expect(employee.reload.current_salary).to have_attributes(id: latest.id, annual_salary: 1_100_000)
    end

    it "is the last one saved when two lines share a date" do
      add(Date.new(2023, 4, 1), 1_100_000)
      correction = add(Date.new(2023, 4, 1), 1_150_000)

      expect(employee.reload.current_salary.id).to eq(correction.id)
    end

    it "waits for an upcoming line's date, and shows its latest correction meanwhile" do
      add(Date.new(2022, 4, 1), 1_000_000)
      add(Date.current + 10, 11_000_000)
      fix = add(Date.current + 10, 1_100_000)

      expect(employee.reload.current_salary.annual_salary).to eq(1_000_000)
      expect(employee.upcoming_salary).to eq(fix)
    end
  end

  describe "audit trail" do
    it "needs who recorded the line" do
      expect(build(:salary_history, recorded_by: nil)).not_to be_valid
    end
  end

  describe "database guarantees" do
    let(:line) { create(:salary_history, added_on: Date.new(2023, 4, 1)) }

    it "refuses any change, even from outside the app" do
      expect {
        described_class.where(id: line.id).update_all(annual_salary: 9_999_999)
      }.to raise_error(ActiveRecord::StatementInvalid, /salary histories are only ever added: they cannot be changed/)
    end

    it "refuses any deletion, even from outside the app" do
      expect {
        described_class.where(id: line.id).delete_all
      }.to raise_error(ActiveRecord::StatementInvalid, /salary histories are only ever added: they cannot be deleted/)
    end

    it "refuses to wipe the table in one go, which skips row-by-row checks" do
      expect { described_class.connection.execute("TRUNCATE salary_histories") }
        .to raise_error(ActiveRecord::StatementInvalid, /cannot be deleted/)
    end

    it "puts the guard back even when replacing the data fails part way" do
      line
      expect { in_savepoint { described_class.without_guard { raise "stopped" } } }.to raise_error("stopped")
      expect { described_class.delete_all }.to raise_error(ActiveRecord::StatementInvalid, /cannot be deleted/)
    end

    it "refuses a line dated before the employee's latest one, so the latest is always the last saved" do
      back_dated = build(:salary_history, employee: line.employee, job_title: line.job_title, added_on: Date.new(2023, 3, 31))

      expect { back_dated.save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid, /dated before the employee's latest line/)
    end

    it "refuses a salary of zero even if model checks are skipped" do
      line = build(:salary_history, annual_salary: 0)

      expect { line.save!(validate: false) }.to raise_error(ActiveRecord::StatementInvalid, /annual_salary_positive/)
    end
  end
end
