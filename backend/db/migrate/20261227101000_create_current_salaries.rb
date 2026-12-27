# Each employee's pay and job title today: their latest line that has
# started. Worked out by a view, not stored, so it changes by itself on the
# day an upcoming line starts. "Today" is India's date, as in the app.
class CreateCurrentSalaries < ActiveRecord::Migration[8.1]
  def up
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

  def down = execute("DROP VIEW current_salaries")
end
