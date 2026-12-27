# For tables whose rows are only ever added. Rails treats saved rows as read
# only, and the database refuses any UPDATE, DELETE or TRUNCATE, even from
# outside the app (make_append_only, in the salary histories migration).
module AppendOnly
  extend ActiveSupport::Concern

  TRIGGERS = %w[append_only_rows append_only_table].freeze

  class_methods do
    # Only for replacing the sample data. In a transaction, because a failure
    # then puts the triggers back along with the rows.
    def without_guard
      transaction do
        TRIGGERS.each { |name| connection.execute("ALTER TABLE #{quoted_table_name} DISABLE TRIGGER #{name}") }
        yield
        TRIGGERS.each { |name| connection.execute("ALTER TABLE #{quoted_table_name} ENABLE TRIGGER #{name}") }
      end
    end
  end

  def readonly? = persisted? || super
end
