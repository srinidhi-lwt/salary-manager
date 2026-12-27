# Stands in for Performance management's ratings export: one row for each
# employee in each cycle. Read when HR creates a cycle.
#   cycle,employee_code,full_name,rating,promoted
class PerformanceRatingsFile
  PATH = Rails.root.join("db/performance_ratings.csv")

  Row = Struct.new(:cycle, :employee_code, :full_name, :rating, :promoted, keyword_init: true)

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

  # Adds the cycle's ratings, all or none. Employees not found here are
  # skipped and counted. A contractor's promotion is ignored: they get the
  # raise for their rating only.
  def load_into!(cycle)
    levels = RatingLevel.all.index_by(&:score)
    mine = rows.select { |r| r.cycle == cycle.name }
    employees = Employee.where(id: mine.map { |r| Employee.id_from_code(r.employee_code) }).index_by(&:id)
    rated_on = [ cycle.ends_on - 16, Date.current ].min
    loaded = 0
    PerformanceReview.transaction do
      mine.each do |row|
        employee = employees[Employee.id_from_code(row.employee_code)]
        next unless employee

        PerformanceReview.create!(review_cycle: cycle, employee:, rating_level: levels.fetch(row.rating),
                                  promoted: row.promoted && !employee.contractor?, rated_on:)
        loaded += 1
      end
    end
    { loaded:, skipped: mine.size - loaded }
  end
end
