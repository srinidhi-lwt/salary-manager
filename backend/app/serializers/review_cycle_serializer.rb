class ReviewCycleSerializer
  def initialize(cycle)
    @cycle = cycle
  end

  def as_json(*) = @cycle.slice(:id, :name, :starts_on, :ends_on, :raise_effective_on, :status).symbolize_keys
end
