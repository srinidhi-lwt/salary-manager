# One rule as HR typed it. Lines apply in order, and where they overlap the
# later one wins, part by part:
#   default:  one rating, everywhere. Raise and promotion only: an amount of
#             money needs one country.
#   country:  what one country changes in the default for a rating. Raise and
#             promotion only.
#   override: one rating, in one country or all, in the departments it names
#             (none named is all). Can also set variable pay and RSUs, when
#             it is for one country.
# A part left empty keeps what the lines before it set.
class RaiseRuleLine < ApplicationRecord
  include AppendOnly

  KINDS = %w[default country override].freeze
  PERCENTS = %i[raise_percent promotion_extra_percent].freeze
  AMOUNTS = %i[rsu_amount variable_pay_amount].freeze
  # Everything a line can set.
  VALUES = [ *PERCENTS, *AMOUNTS ].freeze

  belongs_to :raise_rule_batch

  validates :kind, inclusion: { in: KINDS }
  validates :position, numericality: { only_integer: true, greater_than: 0 }
  validates :raise_percent, presence: true, if: :default?
  PERCENTS.each do |field|
    validates field, numericality: { greater_than_or_equal_to: 0, less_than_or_equal_to: 100 }, allow_nil: true
  end
  # Below the most the column can hold.
  validates(*AMOUNTS, numericality: { greater_than_or_equal_to: 0, less_than: 10**12 }, allow_nil: true)
  validate :whole_hundredths
  validate :amounts_in_one_country
  validate :sets_something
  validate :lists_name_real_rows
  validate :promotion_matches_the_ratings

  # What makes two lines the same rule.
  def signature
    [ kind, rating_level_ids, country_ids.sort, department_ids.sort ] + VALUES.map { |f| self[f]&.to_d }
  end

  def default? = kind == "default"
  def country? = kind == "country"
  def override? = kind == "override"

  def rating_levels = RatingLevel.where(id: rating_level_ids).by_score

  # Does this line set the raise for this country, department and rating?
  def covers?(country_id, department_id, rating_level_id)
    rating_level_ids.include?(rating_level_id) &&
      (country_ids.empty? || country_ids.include?(country_id)) &&
      (department_ids.empty? || department_ids.include?(department_id))
  end

  private

  # Checked on the value as typed: the column itself would round 12.345.
  def whole_hundredths
    VALUES.each do |field|
      typed = BigDecimal(read_attribute_before_type_cast(field).to_s, exception: false)
      errors.add(field, "can have at most 2 decimals") if typed && typed != typed.round(2)
    end
  end

  def amounts_in_one_country
    AMOUNTS.each do |field|
      next if self[field].nil?

      if default?
        errors.add(field, "can't be in the default: an amount needs one country")
      elsif country?
        errors.add(field, "can't be in a country's own rules: use an override")
      elsif country_ids.size != 1
        errors.add(field, "needs exactly one country, for its money")
      end
    end
  end

  def sets_something
    return if default? || VALUES.any? { |field| !self[field].nil? }

    errors.add(:base, "Set at least one of raise, promotion, variable pay or RSUs")
  end

  def lists_name_real_rows
    errors.add(:rating_level_ids, "needs at least one rating") if rating_level_ids.empty?
    { rating_level_ids: RatingLevel, country_ids: Country, department_ids: Department }.each do |field, model|
      ids = self[field]
      next errors.add(field, "must be a list of ids") unless ids.all?(Integer)
      errors.add(field, "names a row that doesn't exist") if model.where(id: ids).count != ids.uniq.size
    end
    if default? && (rating_level_ids.size != 1 || country_ids.any? || department_ids.any?)
      errors.add(:base, "A default line is one rating for every country and department")
    end
    if country? && (rating_level_ids.size != 1 || country_ids.size != 1 || department_ids.any?)
      errors.add(:base, "A country line is one rating in one country, for every department")
    end
    errors.add(:base, "An override is for one rating") if override? && rating_level_ids.size > 1
    errors.add(:base, "An override is for one country, or every country") if override? && country_ids.size > 1
  end

  def promotion_matches_the_ratings
    return unless rating_level_ids.all?(Integer)

    scores = RatingLevel.where(id: rating_level_ids).pluck(:score)
    can_promote = scores.any? { |score| score >= RatingLevel::PROMOTION_FROM_SCORE }
    if default? && can_promote && promotion_extra_percent.nil?
      errors.add(:promotion_extra_percent, "is needed for ratings #{RatingLevel::PROMOTION_FROM_SCORE} and above")
    elsif !can_promote && !promotion_extra_percent.nil?
      errors.add(:promotion_extra_percent, "isn't allowed: a promotion needs #{RatingLevel::PROMOTION_FROM_SCORE} or more")
    end
  end
end
