# A line can come from an appraisal cycle, and then carry variable pay (one
# year's cash) and an RSU grant. They sit beside the salary, never in it.
class AddCycleVariablePayAndRsusToSalaryHistories < ActiveRecord::Migration[8.1]
  def up
    execute "DROP VIEW current_salaries"
    change_table :salary_histories do |t|
      t.references :review_cycle, foreign_key: true
      t.decimal :variable_pay_amount, precision: 14, scale: 2
      t.decimal :rsu_amount, precision: 14, scale: 2
      # A cycle raises an employee once, even if it is somehow published twice.
      t.index %i[employee_id review_cycle_id], unique: true, where: "review_cycle_id IS NOT NULL", name: "one_line_per_cycle"
      t.check_constraint "variable_pay_amount IS NULL OR (variable_pay_amount > 0 AND (reason = 'joining' OR review_cycle_id IS NOT NULL))", name: "variable_pay_on_joining_or_cycle"
      t.check_constraint "rsu_amount IS NULL OR (rsu_amount > 0 AND review_cycle_id IS NOT NULL)", name: "rsu_on_cycle"
    end
    create_view
  end

  def down
    execute "DROP VIEW current_salaries"
    change_table :salary_histories do |t|
      t.remove_check_constraint name: "variable_pay_on_joining_or_cycle"
      t.remove_check_constraint name: "rsu_on_cycle"
      t.remove :review_cycle_id, :variable_pay_amount, :rsu_amount
    end
    create_view
  end

  private

  # s.* lists the columns there are now, so the view is made again.
  def create_view
    execute <<~SQL
      CREATE VIEW current_salaries WITH (security_invoker = true) AS
      SELECT s.* FROM salary_histories s
      WHERE s.added_on <= (now() AT TIME ZONE 'Asia/Kolkata')::date
        AND NOT EXISTS (
          SELECT 1 FROM salary_histories later
          WHERE later.employee_id = s.employee_id
            AND later.added_on <= (now() AT TIME ZONE 'Asia/Kolkata')::date
            AND later.id > s.id
        );
    SQL
  end
end
