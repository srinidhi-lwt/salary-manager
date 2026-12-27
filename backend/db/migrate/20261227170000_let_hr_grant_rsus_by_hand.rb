# HR can give an employee RSUs outside an appraisal cycle: a line of its own,
# with the salary and title as they were.
class LetHrGrantRsusByHand < ActiveRecord::Migration[8.1]
  def up
    change_table :salary_histories do |t|
      t.remove_check_constraint name: "reason_allowed"
      t.remove_check_constraint name: "rsu_on_cycle"
      t.check_constraint "reason IN ('joining', 'annual_raise', 'promotion', 'correction', 'rsu_grant')", name: "reason_allowed"
      t.check_constraint "rsu_amount IS NULL OR (rsu_amount > 0 AND (review_cycle_id IS NOT NULL OR reason = 'rsu_grant'))", name: "rsu_on_cycle_or_grant"
      t.check_constraint "reason <> 'rsu_grant' OR (rsu_amount IS NOT NULL AND review_cycle_id IS NULL)", name: "grant_has_rsus"
    end
  end

  # Fails while there are such lines: they can't be deleted.
  def down
    change_table :salary_histories do |t|
      t.remove_check_constraint name: "grant_has_rsus"
      t.remove_check_constraint name: "rsu_on_cycle_or_grant"
      t.remove_check_constraint name: "reason_allowed"
      t.check_constraint "reason IN ('joining', 'annual_raise', 'promotion', 'correction')", name: "reason_allowed"
      t.check_constraint "rsu_amount IS NULL OR (rsu_amount > 0 AND review_cycle_id IS NOT NULL)", name: "rsu_on_cycle"
    end
  end
end
