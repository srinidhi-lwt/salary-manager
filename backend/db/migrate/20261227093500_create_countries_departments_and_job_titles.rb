# The lists HR picks from. A job title belongs to one department, and its
# level is its place on the way up: the next level is the next promotion.
class CreateCountriesDepartmentsAndJobTitles < ActiveRecord::Migration[8.1]
  def change
    create_table :countries do |t|
      t.string :code, limit: 2, null: false, index: { unique: true }
      t.string :name, null: false, index: { unique: true }
      t.string :currency, limit: 3, null: false
      t.timestamps
    end

    create_table :departments do |t|
      t.string :name, null: false, index: { unique: true }
      t.timestamps
    end

    create_table :job_titles do |t|
      t.references :department, null: false, foreign_key: true, index: false
      t.string :title, null: false, index: { unique: true }
      t.integer :level, null: false
      t.timestamps
      t.index %i[department_id level], unique: true
      t.check_constraint "level > 0", name: "level_positive"
    end
  end
end
