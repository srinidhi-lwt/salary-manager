FactoryBot.define do
  factory :raise_rule_batch do
    review_cycle
    created_by { association :user }
  end

  factory :raise_rule_line do
    raise_rule_batch
    sequence(:position)
    kind { "default" }
    rating_level_ids { [ create(:rating_level).id ] }
    country_ids { [] }
    department_ids { [] }
    raise_percent { 14 }
    promotion_extra_percent { 5 }
  end

  factory :raise_rule do
    raise_rule_batch
    review_cycle { raise_rule_batch.review_cycle }
    raise_rule_line { association :raise_rule_line, raise_rule_batch: }
    country
    department
    rating_level
    raise_percent { 14 }
    promotion_extra_percent { 5 }
  end
end
