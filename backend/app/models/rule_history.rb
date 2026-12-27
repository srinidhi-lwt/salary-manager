# Who set each rule that is in force now, and when: the Apply it first came
# in, if it has stayed the same in every Apply since.
class RuleHistory
  # batches: every rule set applied to a cycle, newest first.
  def initialize(batches)
    @batches = batches
  end

  def default = since { |lines| signatures(lines.select(&:default?)) }

  # One country's own numbers count together, as one rule.
  def country(id) = since { |lines| signatures(lines.select { |line| line.country? && line.country_ids == [ id ] }) }

  def override(line) = since { |lines| signatures(lines.select(&:override?)).include?(line.signature) }

  private

  # The oldest Apply that gives the same answer as now, with no break since.
  def since
    now = yield(@batches.first.lines)
    first = @batches.take_while { |batch| yield(batch.lines) == now }.last
    { by: first.created_by.name, at: first.created_at.iso8601 }
  end

  def signatures(lines) = lines.map(&:signature)
end
