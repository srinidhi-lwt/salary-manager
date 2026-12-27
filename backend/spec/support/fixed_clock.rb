# Every test runs at the same moment, whatever the day: 23 Dec 2026, 10:00 in
# India. travel_to moves the app's clock from there.
#
# The current_salaries view reads the database's own clock, which travel_to
# can't move. So each test reads a copy of the view that takes the time from a
# setting, kept in step with the app's clock. Only now() is swapped; the rest
# is the real view. It all happens in the test's transaction, so nothing stays.
module FixedClock
  include ActiveSupport::Testing::TimeHelpers

  NOW = Time.utc(2026, 12, 23, 4, 30)
  DATABASE_NOW = "(current_setting('test.now'))::timestamp with time zone"

  def travel_to(time, **options, &block)
    return super.tap { tell_database_the_time } unless block

    super do
      tell_database_the_time
      block.call
    end
  end

  def use_fixed_clock
    travel_to NOW
    connection = ActiveRecord::Base.connection
    view = connection.select_value("SELECT pg_get_viewdef('current_salaries')")
    raise "current_salaries no longer reads now(): update #{__FILE__}" unless view.include?("now()")

    connection.execute("CREATE OR REPLACE VIEW current_salaries WITH (security_invoker='true') AS #{view.gsub('now()', DATABASE_NOW)}")
  end

  private

  def tell_database_the_time
    ActiveRecord::Base.connection.execute("SET LOCAL test.now = '#{Time.now.utc.iso8601}'")
  end
end

RSpec.configure do |config|
  config.include FixedClock
  config.before { use_fixed_clock }
  config.after { travel_back }
end
