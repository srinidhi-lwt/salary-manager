# The yearly appraisal, April to March, and each employee's rating in it.
# Ratings are sent by the Performance management system and only read here.
class CreateReviewCyclesAndRatings < ActiveRecord::Migration[8.1]
  def up
    create_table :rating_levels do |t|
      t.integer :score, null: false, index: { unique: true }
      t.integer :out_of, null: false
      t.string :label, null: false
      t.timestamps
      t.check_constraint "score BETWEEN 1 AND out_of", name: "score_within_scale"
    end

    create_table :review_cycles do |t|
      t.string :name, null: false, index: { unique: true }
      t.date :starts_on, null: false, index: { unique: true }
      t.date :ends_on, null: false
      t.date :raise_effective_on, null: false
      t.string :status, null: false, default: "draft"
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.timestamps
      t.check_constraint "starts_on < ends_on AND ends_on < raise_effective_on", name: "dates_in_order"
      t.check_constraint "status IN ('draft', 'published')", name: "status_allowed"
    end

    create_table :performance_reviews do |t|
      t.references :review_cycle, null: false, foreign_key: true, index: false
      t.references :employee, null: false, foreign_key: true
      t.references :rating_level, null: false, foreign_key: true
      t.boolean :promoted, null: false, default: false
      t.date :rated_on, null: false
      t.datetime :created_at, null: false
      t.index %i[review_cycle_id employee_id], unique: true
    end
    execute "SELECT make_append_only('performance_reviews')"
  end

  def down
    drop_table :performance_reviews
    drop_table :review_cycles
    drop_table :rating_levels
  end
end
