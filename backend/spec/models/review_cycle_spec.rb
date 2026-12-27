require "rails_helper"

RSpec.describe ReviewCycle do
  let(:hr) { create(:user) }
  let(:today) { Date.new(2026, 12, 23) }

  it "runs April to March, with raises from the 1 April after" do
    expect(described_class.for_year(2026, created_by: hr)).to have_attributes(
      name: "FY 2026–27", starts_on: Date.new(2026, 4, 1), ends_on: Date.new(2027, 3, 31),
      raise_effective_on: Date.new(2027, 4, 1), status: "draft"
    )
    expect(described_class.name_for(2099)).to eq("FY 2099–00")
  end

  it "knows which financial year a day is in" do
    expect(described_class.year_of(Date.new(2027, 3, 31))).to eq(2026)
    expect(described_class.year_of(Date.new(2027, 4, 1))).to eq(2027)
  end

  describe ".years_to_create" do
    it "goes from FY 2023–24 to next year, without the ones that exist" do
      described_class.for_year(2025, created_by: hr).save!

      expect(described_class.years_to_create(today)).to eq([ 2023, 2024, 2026, 2027 ])
    end

    it "leaves out years older than a published cycle: they could never be published" do
      described_class.for_year(2024, created_by: hr).tap { |c| c.status = "published" }.save!

      expect(described_class.years_to_create(today)).to eq([ 2025, 2026, 2027 ])
    end
  end

  it "counts whole months to the raise date" do
    cycle = described_class.for_year(2026, created_by: hr)

    expect(cycle.months_until_raise(Date.new(2026, 12, 23))).to eq(3)
    expect(cycle.months_until_raise(Date.new(2027, 3, 1))).to eq(1)
    expect(cycle.months_until_raise(Date.new(2027, 3, 2))).to eq(0)
    expect(cycle.months_until_raise(Date.new(2027, 6, 1))).to eq(0)
  end
end
