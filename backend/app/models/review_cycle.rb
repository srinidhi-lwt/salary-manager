# One yearly appraisal cycle: rated from April to March, with raises from
# the 1 April after. A draft until HR publishes it.
class ReviewCycle < ApplicationRecord
  STATUSES = %w[draft published].freeze
  # The first year HR can create a cycle for: FY 2023–24.
  FIRST_YEAR = 2023

  belongs_to :created_by, class_name: "User"
  has_many :performance_reviews, dependent: :restrict_with_error
  has_many :raise_rule_batches, dependent: :restrict_with_error

  validates :name, presence: true, uniqueness: true
  validates :starts_on, :ends_on, :raise_effective_on, presence: true
  validates :status, inclusion: { in: STATUSES }

  scope :newest_first, -> { order(starts_on: :desc) }
  scope :draft, -> { where(status: "draft") }
  scope :published, -> { where(status: "published") }

  class << self
    # FY 2026–27 rates 1 Apr 2026 – 31 Mar 2027, with raises from 1 Apr 2027.
    def for_year(year, created_by:)
      new(name: name_for(year), starts_on: Date.new(year, 4, 1), ends_on: Date.new(year + 1, 3, 31),
          raise_effective_on: Date.new(year + 1, 4, 1), created_by:)
    end

    def name_for(year) = format("FY %<from>d–%<to>02d", from: year, to: (year + 1) % 100)

    # The financial year a day falls in, by the year it starts.
    def year_of(day) = day.month >= 4 ? day.year : day.year - 1

    # Up to next year, without those that exist. Nothing older than a
    # published cycle either: cycles are published oldest first, so an older
    # one could never be published.
    def years_to_create(today = Date.current)
      taken = pluck(:starts_on).map(&:year)
      last_published = published.maximum(:starts_on)&.year
      first = last_published ? last_published + 1 : FIRST_YEAR
      (first..year_of(today) + 1).to_a - taken
    end
  end

  def draft? = status == "draft"

  # Whole months from a day to the raise date.
  def months_until_raise(today = Date.current)
    (1..).take_while { |months| today.advance(months:) <= raise_effective_on }.size
  end
end
