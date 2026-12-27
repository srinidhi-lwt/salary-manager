# One rule set, as the rules page shows it: the default, what countries
# change in it, and the overrides in order.
class RuleSetSerializer
  def initialize(batch)
    @batch = batch
  end

  def as_json(*)
    {
      batch_id: @batch.id,
      default: lines("default").map { |line| { rating_level_id: line.rating_level_ids.first, **values(line) } },
      countries: lines("country").map do |line|
        { country_id: line.country_ids.first, rating_level_id: line.rating_level_ids.first, **values(line, RaiseRuleLine::PERCENTS) }
      end,
      overrides: lines("override").map do |line|
        { rating_level_ids: line.rating_level_ids, country_ids: line.country_ids, department_ids: line.department_ids, **values(line) }
      end
    }
  end

  private

  def lines(kind) = @batch.lines.select { |line| line.kind == kind }
  def values(line, fields = RaiseRuleLine::VALUES) = fields.to_h { |field| [ field, line[field]&.to_f ] }
end
