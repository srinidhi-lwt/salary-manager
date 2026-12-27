FactoryBot.define do
  factory :rating_level do
    score { 9 }
    out_of { 10 }
    label { "Beyond expectations" }
    initialize_with { RatingLevel.find_or_initialize_by(score:) }
  end

  factory :review_cycle do
    name { "FY 2026–27" }
    starts_on { Date.new(2026, 4, 1) }
    ends_on { Date.new(2027, 3, 31) }
    raise_effective_on { Date.new(2027, 4, 1) }
    status { "draft" }
    created_by { association :user }
    initialize_with { ReviewCycle.find_or_initialize_by(name:) }

    trait :published do
      name { "FY 2025–26" }
      starts_on { Date.new(2025, 4, 1) }
      ends_on { Date.new(2026, 3, 31) }
      raise_effective_on { Date.new(2026, 4, 1) }
      status { "published" }
    end
  end

  factory :performance_review do
    review_cycle
    employee
    rating_level
    promoted { false }
    rated_on { Date.new(2027, 3, 15) }
  end
end
