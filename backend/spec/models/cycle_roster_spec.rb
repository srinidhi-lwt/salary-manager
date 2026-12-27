require "rails_helper"

RSpec.describe CycleRoster do
  before { ReferenceData.load! }

  let(:cycle) { create(:review_cycle, created_by: User.first) } # raises from 1 Apr 2027
  let(:india) { Country.find_by!(code: "IN") }
  let(:germany) { Country.find_by!(code: "DE") }
  let(:summary) { described_class.new(cycle).summary }

  def employee(country: india, joined_on: Date.new(2020, 1, 1), **attrs)
    create(:employee, :with_salary, country:, joined_on:, **attrs)
  end

  def rated(score, promoted: false, **attrs)
    employee(**attrs).tap do |someone|
      create(:performance_review, review_cycle: cycle, employee: someone, promoted:, rating_level: RatingLevel.find_by!(score:))
    end
  end

  def in_cycle = described_class.new(cycle).in_cycle

  describe "who is in it" do
    it "takes rated employees, wherever they work" do
      members = [ rated(9, promoted: true), rated(7, country: germany) ]

      expect(in_cycle).to match_array(members)
      expect(summary).to include(rated: 2, in_cycle: 2, promoted: 1, not_rated: 0)
      expect(summary[:by_country]).to contain_exactly({ country_id: india.id, people: 1, by_score: { 9 => 1 } },
                                                      { country_id: germany.id, people: 1, by_score: { 7 => 1 } })
      expect(summary[:by_department].sole).to include(people: 2, by_score: { 9 => 1, 7 => 1 })
    end

    it "leaves out anyone leaving within 60 days after the raise date" do
      rated(9, last_working_day: Date.new(2027, 5, 30))
      stays_longer = rated(6, last_working_day: Date.new(2027, 5, 31))

      expect(in_cycle).to eq([ stays_longer ])
      expect(summary[:left_out]).to eq("on_notice" => 1, "too_new" => 0)
    end

    it "leaves out anyone who joined under 6 months before" do
      rated(8, joined_on: Date.new(2026, 10, 2))
      exactly_six = rated(8, joined_on: Date.new(2026, 10, 1))

      expect(in_cycle).to eq([ exactly_six ])
      expect(summary).to include(left_out: { "on_notice" => 0, "too_new" => 1 }, joined_before: Date.new(2026, 10, 1))
    end

    it "takes contractors too, with the same dates, and never as promoted" do
      rated_ten = rated(10, promoted: true, employment_type: "contractor")
      unrated = employee(employment_type: "contractor")
      employee(employment_type: "contractor", last_working_day: Date.new(2027, 4, 30))

      expect(in_cycle).to contain_exactly(rated_ten, unrated)
      expect(summary).to include(in_cycle: 2, contractors: 2, promoted: 0, not_rated: 1, left_out: { "on_notice" => 1, "too_new" => 0 })
    end
  end

  describe "without a rating" do
    it "counts as a 6, not promoted, when they work here on the raise date" do
      unrated = employee
      employee(last_working_day: Date.new(2026, 6, 30)) # left before
      employee(joined_on: Date.new(2027, 5, 1))         # joins after

      expect(in_cycle).to eq([ unrated ])
      expect(summary).to include(rated: 0, not_rated: 1, default_score: 6, promoted: 0)
      expect(summary[:by_country].sole[:by_score]).to eq(6 => 1)
    end
  end

  describe "once published" do
    let!(:rated_one) { rated(9) }
    let!(:unrated_one) { employee }

    before do
      [ rated_one, unrated_one ].each do |someone|
        create(:salary_history, employee: someone, job_title: someone.job_title, annual_salary: 1_300_000,
                                added_on: cycle.raise_effective_on, reason: "annual_raise", review_cycle: cycle)
      end
      cycle.update!(status: "published")
    end

    it "still has everyone who got a raise, unrated employees too" do
      expect(in_cycle).to contain_exactly(rated_one, unrated_one)
      expect(summary).to include(in_cycle: 2, not_rated: 1)
    end

    it "leaves out contractors when it was published without them" do
      employee(employment_type: "contractor")

      expect(in_cycle).to contain_exactly(rated_one, unrated_one)
      expect(summary).to include(in_cycle: 2, contractors: 0)
    end

    it "stays the same when someone resigns afterwards" do
      unrated_one.update!(last_working_day: Date.new(2027, 4, 20))

      expect(in_cycle).to contain_exactly(rated_one, unrated_one)
      expect(summary[:left_out]).to eq("on_notice" => 0, "too_new" => 0)
    end
  end
end
