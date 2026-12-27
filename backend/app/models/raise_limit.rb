# How far HR can change pay by hand. Raises and promotions can add up to 30%
# in any 12 months, however they are split; a correction can go 30% either
# way. An appraisal cycle's raises don't count. A raise counts as corrected:
# the corrections right after it replace its amount.
class RaiseLimit
  PERCENT = 30
  MONTHS = 12
  CENT = BigDecimal("0.01")

  # lines: the employee's whole pay history, oldest first. RSUs and
  # variable pay given by hand don't change pay, so one between a raise and
  # its correction is skipped.
  def initialize(lines)
    @lines = lines.reject(&:extra?)
    @pay = lines.last.annual_salary
  end

  # What the raises in the 12 months before a day have multiplied pay by:
  # 1 is none, 1.3 the whole limit. Kept as fractions, so nothing is lost
  # to rounding on the way.
  def used(on)
    from = on.months_ago(MONTHS)
    lines.each_with_index.reduce(1r) do |growth, (line, at)|
      next growth unless at.positive? && line.added_on > from && counts?(line)

      settled = lines[(at + 1)..].take_while { |later| later.reason == "correction" }.last || line
      growth * [ settled.annual_salary.to_r / lines[at - 1].annual_salary.to_r, 1r ].max
    end
  end

  # The pay a raise can go to from a day: more than now, up to the limit.
  def raise_range(on)
    (pay + CENT)..highest(on)
  end

  def highest(on) = to_cents(pay.to_r * (100 + PERCENT) / 100 / used(on), :floor)

  def correction_range
    to_cents(pay.to_r * (100 - PERCENT) / 100, :ceil)..to_cents(pay.to_r * (100 + PERCENT) / 100, :floor)
  end

  private

  attr_reader :lines, :pay

  def counts?(line) = line.review_cycle_id.nil? && line.reason.in?(%w[annual_raise promotion])
  def to_cents(amount, direction) = BigDecimal((amount * 100).public_send(direction)) / 100
end
