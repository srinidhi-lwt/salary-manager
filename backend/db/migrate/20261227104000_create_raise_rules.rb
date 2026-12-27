# The rules that turn ratings into raises.
#   raise_rule_batches: one Apply by HR.
#   raise_rule_lines:   the rules as HR typed them, in order.
#   raise_rules:        what they come to for each country, department and
#                       rating. The latest row for each is in force.
# All three are only added to, so it stays clear which rule gave a raise.
class CreateRaiseRules < ActiveRecord::Migration[8.1]
  def up
    create_table :raise_rule_batches do |t|
      t.references :review_cycle, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.datetime :created_at, null: false
    end

    create_table :raise_rule_lines do |t|
      t.references :raise_rule_batch, null: false, foreign_key: true, index: false
      t.integer :position, null: false
      t.string :kind, null: false
      %i[rating_level_ids country_ids department_ids].each { |list| t.jsonb list, null: false, default: [] }
      values(t, required: false)
      t.datetime :created_at, null: false
      t.index %i[raise_rule_batch_id position], unique: true
      t.check_constraint "kind IN ('default', 'country', 'override')", name: "kind_allowed"
    end

    create_table :raise_rules do |t|
      t.references :review_cycle, null: false, foreign_key: true, index: false
      t.references :country, null: false, foreign_key: true
      t.references :department, null: false, foreign_key: true
      t.references :rating_level, null: false, foreign_key: true
      t.references :raise_rule_batch, null: false, foreign_key: true
      t.references :raise_rule_line, null: false, foreign_key: true
      values(t, required: true)
      t.datetime :created_at, null: false
      t.index %i[review_cycle_id country_id department_id rating_level_id], name: "index_raise_rules_on_combination"
    end

    %w[raise_rule_batches raise_rule_lines raise_rules].each { |table| execute "SELECT make_append_only('#{table}')" }
  end

  def down
    drop_table :raise_rules
    drop_table :raise_rule_lines
    drop_table :raise_rule_batches
  end

  private

  def values(table, required:)
    table.decimal :raise_percent, precision: 5, scale: 2, null: !required
    table.decimal :promotion_extra_percent, precision: 5, scale: 2
    table.decimal :rsu_amount, precision: 14, scale: 2, null: !required, default: (0 if required)
    table.decimal :variable_pay_amount, precision: 14, scale: 2, null: !required, default: (0 if required)
    table.check_constraint "raise_percent BETWEEN 0 AND 100", name: "raise_percent_in_range"
    table.check_constraint "promotion_extra_percent BETWEEN 0 AND 100", name: "promotion_extra_in_range"
    table.check_constraint "rsu_amount >= 0 AND variable_pay_amount >= 0", name: "amounts_not_negative"
  end
end
