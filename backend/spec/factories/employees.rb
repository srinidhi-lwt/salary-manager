FactoryBot.define do
  factory :employee do
    sequence(:full_name) { |n| "Employee #{n}" }
    sequence(:email) { |n| "employee#{n}@acme.example" }
    country
    employment_type { "full_time" }
    joined_on { Date.new(2022, 4, 1) }
    # As sent by the Joining and Leaving system: empty while they stay.
    last_working_day { nil }

    trait :exited do
      last_working_day { Date.new(2024, 3, 31) }
    end
  end
end
