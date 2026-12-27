# Stands in for Performance management's ratings export: one row for each
# employee in each cycle. Read when HR creates a cycle.
#   cycle,employee_code,full_name,rating,promoted
#
# There are two, one for each set of sample employees: the 20 hand-picked
# and the 10,000.
class PerformanceRatingsFile
  PATH = Rails.root.join("db/performance_ratings.csv")
  PATHS = [ PATH, Rails.root.join("db/performance_ratings_10000.csv") ].freeze
  BATCH_SIZE = 1_000

  Row = Struct.new(:cycle, :employee_code, :full_name, :rating, :promoted, keyword_init: true)

  # The file about the employees we have. Codes start at ACM-00001 in both
  # sets, so the name has to match too.
  def self.ours = PATHS.map { |path| new(path) }.find(&:about_our_employees?) || new

  def initialize(path = PATH)
    @path = path
  end

  def rows
    return [] unless File.exist?(@path)

    File.readlines(@path, chomp: true).drop(1).reject(&:blank?).map do |line|
      cycle, code, name, rating, promoted = line.split(",", -1).map(&:strip)
      Row.new(cycle:, employee_code: code, full_name: name, rating: Integer(rating), promoted: promoted == "yes")
    end
  end

  def about_our_employees?
    first = rows.first
    first.present? && Employee.exists?(id: Employee.id_from_code(first.employee_code), full_name: first.full_name)
  end

  # Adds the cycle's ratings, all or none. Employees not found here are
  # skipped and counted. A promotion is ignored for a contractor, who gets
  # the raise only, and for a rating too low for one.
  def load_into!(cycle)
    levels = RatingLevel.all.index_by(&:score)
    mine = rows.select { |r| r.cycle == cycle.name }
    employees = Employee.where(id: mine.map { |r| Employee.id_from_code(r.employee_code) }).index_by(&:id)
    rated_on = [ cycle.ends_on - 16, Date.current ].min
    reviews = mine.filter_map do |row|
      employee = employees[Employee.id_from_code(row.employee_code)] or next
      level = levels.fetch(row.rating)
      { review_cycle_id: cycle.id, employee_id: employee.id, rating_level_id: level.id,
        promoted: row.promoted && level.promotion_allowed? && !employee.contractor?, rated_on: }
    end
    PerformanceReview.transaction { reviews.each_slice(BATCH_SIZE) { |batch| PerformanceReview.insert_all!(batch) } }
    { loaded: reviews.size, skipped: mine.size - reviews.size }
  end
end
