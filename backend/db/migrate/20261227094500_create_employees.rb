# Employees come from ACME's Joining and Leaving system; this app reads them.
# No salary or job title here: both come from the pay history.
class CreateEmployees < ActiveRecord::Migration[8.1]
  def change
    create_table :employees do |t|
      t.string :full_name, null: false
      t.string :email, null: false, index: { unique: true }
      t.references :country, null: false, foreign_key: true
      t.string :employment_type, null: false
      t.date :joined_on, null: false
      t.date :last_working_day, index: true
      t.timestamps
      t.check_constraint "employment_type IN ('full_time', 'contractor')", name: "employment_type_allowed"
      t.check_constraint "last_working_day >= joined_on", name: "leaves_after_joining"
    end
  end
end
