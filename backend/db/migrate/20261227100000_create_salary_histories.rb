# Pay history: one row for each change, never edited or deleted. The
# database enforces that itself, so a bug or a direct edit can't rewrite it:
#   - make_append_only(table) adds triggers that refuse UPDATE, DELETE and
#     TRUNCATE. Later tables of record use it too.
#   - A line can't be dated before the employee's latest one, so the latest
#     line is always the last one saved.
class CreateSalaryHistories < ActiveRecord::Migration[8.1]
  def up
    create_table :salary_histories do |t|
      t.references :employee, null: false, foreign_key: true, index: false
      t.references :country, null: false, foreign_key: true
      t.references :job_title, null: false, foreign_key: true
      t.decimal :annual_salary, precision: 14, scale: 2, null: false
      t.string :currency, limit: 3, null: false
      t.date :added_on, null: false
      t.string :reason, null: false
      t.text :note
      t.references :recorded_by, null: false, foreign_key: { to_table: :users }
      # No updated_at: a line is never updated.
      t.datetime :created_at, null: false
      t.index %i[employee_id added_on]
      t.index %i[reason added_on]
      t.check_constraint "annual_salary > 0", name: "annual_salary_positive"
      t.check_constraint "reason IN ('joining', 'annual_raise', 'promotion', 'correction')", name: "reason_allowed"
      t.check_constraint "reason <> 'correction' OR btrim(note) <> ''", name: "correction_has_a_note"
    end

    execute <<~SQL
      CREATE FUNCTION refuse_change() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        RAISE EXCEPTION '% are only ever added: they cannot be %', replace(TG_TABLE_NAME, '_', ' '),
          CASE TG_OP WHEN 'UPDATE' THEN 'changed' ELSE 'deleted' END;
      END
      $$;

      CREATE FUNCTION make_append_only(target regclass) RETURNS void LANGUAGE plpgsql AS $$
      BEGIN
        EXECUTE format('CREATE TRIGGER append_only_rows BEFORE UPDATE OR DELETE ON %s FOR EACH ROW EXECUTE FUNCTION refuse_change()', target);
        EXECUTE format('CREATE TRIGGER append_only_table BEFORE TRUNCATE ON %s FOR EACH STATEMENT EXECUTE FUNCTION refuse_change()', target);
      END
      $$;

      SELECT make_append_only('salary_histories');

      CREATE FUNCTION refuse_back_dated_pay() RETURNS trigger LANGUAGE plpgsql AS $$
      BEGIN
        IF EXISTS (SELECT 1 FROM salary_histories s WHERE s.employee_id = NEW.employee_id AND s.added_on > NEW.added_on) THEN
          RAISE EXCEPTION 'a salary line can''t be dated before the employee''s latest line';
        END IF;
        RETURN NEW;
      END
      $$;
      CREATE TRIGGER no_back_dating BEFORE INSERT ON salary_histories
        FOR EACH ROW EXECUTE FUNCTION refuse_back_dated_pay();
    SQL
  end

  def down
    drop_table :salary_histories
    execute "DROP FUNCTION refuse_back_dated_pay(); DROP FUNCTION make_append_only(regclass); DROP FUNCTION refuse_change();"
  end
end
