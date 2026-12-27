# HR can give an employee variable pay outside an appraisal cycle, as with
# RSUs: a line of its own, with the salary and title as they were.
class LetHrGiveVariablePayByHand < ActiveRecord::Migration[8.1]
  def up
    change_table :salary_histories do |t|
      t.remove_check_constraint name: "reason_allowed"
      t.remove_check_constraint name: "variable_pay_on_joining_or_cycle"
      t.check_constraint "reason IN ('joining', 'annual_raise', 'promotion', 'correction', 'rsu_grant', 'variable_pay')", name: "reason_allowed"
      t.check_constraint "variable_pay_amount IS NULL OR (variable_pay_amount > 0 AND (review_cycle_id IS NOT NULL OR reason IN ('joining', 'variable_pay')))",
                         name: "variable_pay_where_given"
      t.check_constraint "reason <> 'variable_pay' OR (variable_pay_amount IS NOT NULL AND review_cycle_id IS NULL)", name: "variable_pay_has_amount"
    end
  end

  # Fails while there are such lines: they can't be deleted.
  def down
    change_table :salary_histories do |t|
      t.remove_check_constraint name: "variable_pay_has_amount"
      t.remove_check_constraint name: "variable_pay_where_given"
      t.remove_check_constraint name: "reason_allowed"
      t.check_constraint "reason IN ('joining', 'annual_raise', 'promotion', 'correction', 'rsu_grant')", name: "reason_allowed"
      t.check_constraint "variable_pay_amount IS NULL OR (variable_pay_amount > 0 AND (reason = 'joining' OR review_cycle_id IS NOT NULL))",
                         name: "variable_pay_on_joining_or_cycle"
    end
  end
end
