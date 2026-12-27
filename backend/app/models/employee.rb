class Employee < ApplicationRecord
  CODE_FORMAT = "ACM-%05d".freeze
  EMPLOYMENT_TYPES = %w[full_time contractor].freeze

  belongs_to :country
  has_many :salary_histories, -> { chronological }, dependent: :restrict_with_exception, inverse_of: :employee
  has_many :performance_reviews, dependent: :restrict_with_exception
  has_one :current_salary, inverse_of: :employee
  # A change recorded ahead of its date.
  has_one :upcoming_salary, -> { where(added_on: Date.current.tomorrow..).order(id: :desc) },
          class_name: "SalaryHistory", inverse_of: false

  normalizes :email, with: ->(email) { email.strip.downcase }
  normalizes :full_name, with: ->(name) { name.squish }

  validates :full_name, presence: true, length: { maximum: 120 }
  validates :email, presence: true, uniqueness: { message: "is already used by another employee" },
                    format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :employment_type, inclusion: { in: EMPLOYMENT_TYPES }
  validates :joined_on, presence: true

  # The last working day is known while the employee serves their notice, so
  # it is often ahead. Up to and including that day they still work here
  # (active, "on notice"); from the next day, they have left.
  scope :active, ->(today = Date.current) { where("employees.last_working_day IS NULL OR employees.last_working_day >= ?", today) }
  scope :exited, ->(today = Date.current) { where(last_working_day: ...today) }
  scope :on_notice, ->(today = Date.current) { where(last_working_day: today..) }

  # ACM-00042 is employee 42. Ids are never used twice, so neither are codes.
  def self.id_from_code(code) = code.to_s.strip.upcase[/\AACM-(\d+)\z/, 1]&.to_i

  def code = id && format(CODE_FORMAT, id)
  def currency = country&.currency
  def job_title = current_salary&.job_title
  def department = job_title&.department

  def contractor? = employment_type == "contractor"
  def leaving? = last_working_day.present?
  def exited?(today = Date.current) = leaving? && last_working_day < today
  def on_notice?(today = Date.current) = leaving? && last_working_day >= today

  def status(today = Date.current)
    return "exited" if exited?(today)

    on_notice?(today) ? "on_notice" : "active"
  end
end
