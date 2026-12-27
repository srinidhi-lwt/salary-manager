# Read only: an employee's pay and job title today, from the
# current_salaries view.
class CurrentSalary < ApplicationRecord
  belongs_to :employee
  belongs_to :country
  belongs_to :job_title
  belongs_to :recorded_by, class_name: "User"

  def readonly? = true
end
