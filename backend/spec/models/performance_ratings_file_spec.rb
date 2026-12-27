require "rails_helper"

RSpec.describe PerformanceRatingsFile do
  it "holds the 20 play employees's ratings from FY 2023–24, and FY 2026–27's as the play list says" do
    rows = described_class.new.rows
    expected = PlayPeople::LIST.each_with_index.filter_map do |p, i|
      [ format("ACM-%05d", i + 1), p[:name], p[:rating], p[:promoted] || false ] if p[:rating]
    end

    expect(rows.map(&:cycle).uniq).to eq([ "FY 2023–24", "FY 2024–25", "FY 2025–26", "FY 2026–27" ])
    latest = rows.select { |r| r.cycle == "FY 2026–27" }
    expect(latest.map { |r| [ r.employee_code, r.full_name, r.rating, r.promoted ] }).to eq(expected)
  end

  it "rates only people employed in each past cycle, promoting only at 8 or more" do
    rows = described_class.new.rows
    expect(rows.group_by(&:cycle).transform_values(&:size)).to eq("FY 2023–24" => 17, "FY 2024–25" => 17, "FY 2025–26" => 18,
                                                                  "FY 2026–27" => 19)
    # Ava Thompson has no FY 2024–25 rating: counts as 6.
    expect(rows.select { |r| r.cycle == "FY 2024–25" }.map(&:full_name)).not_to include("Ava Thompson")
    expect(rows.select(&:promoted).map(&:rating)).to all(be >= 8)
    joined = PlayPeople::LIST.to_h { |p| [ p[:name], p[:joined_on] ] }
    rows.each { |r| expect(joined.fetch(r.full_name)).to be < Date.new(Integer(r.cycle[3, 4]) + 1, 3, 31) }
  end

  it "ignores a contractor's promotion, and keeps their rating" do
    [ 8, 9, 10 ].each { |score| create(:rating_level, score:, label: "Rated #{score}") }
    contractor = create(:employee, employment_type: "contractor")
    cycle = create(:review_cycle)
    file = Rails.root.join("tmp/ratings#{ENV['TEST_ENV_NUMBER']}.csv")
    file.write("cycle,employee_code,full_name,rating,promoted\n#{cycle.name},#{contractor.code},#{contractor.full_name},9,yes\n")

    expect(described_class.new(file).load_into!(cycle)).to eq(loaded: 1, skipped: 0)
    expect(contractor.performance_reviews.sole).to have_attributes(promoted: false, rating_level: having_attributes(score: 9))
  ensure
    file&.delete
  end

  it "picks the file about the employees we have, by name as well as code" do
    expect(described_class.ours.rows.size).to eq(71) # nobody yet

    someone = create(:employee, id: 1, full_name: "Fatima Hughes")
    rows = described_class.ours.rows
    expect(rows.size).to eq(8_910)
    expect(rows.map(&:cycle).uniq).to eq([ "FY 2026–27" ])

    Employee.where(id: someone.id).update_all(full_name: "Aarav Sharma")
    expect(described_class.ours.rows.size).to eq(71)
  end

  it "reads nothing from a missing file" do
    expect(described_class.new(Rails.root.join("tmp/no-such.csv")).rows).to eq([])
  end
end
