# The real app for the browser tests, with two things a test needs:
#   - the date never moves: it is always 23 Dec 2026, 10:00 in India;
#   - POST /e2e/reset puts the 20 play employees back (?cycles=none: with
#     joining pay only).
# It empties the pay tables, so it runs on one database only.
ENV["RAILS_ENV"] = "test"
require_relative "../backend/config/environment"
require "active_support/testing/time_helpers"

config = ActiveRecord::Base.connection_db_config.configuration_hash
unless config[:database] == "salary_manager_e2e" && [ nil, "", "localhost", "127.0.0.1" ].include?(config[:host])
  abort "The browser tests only run on a local database named salary_manager_e2e"
end

Object.new.extend(ActiveSupport::Testing::TimeHelpers).travel_to(Time.utc(2026, 12, 23, 4, 30))

# The view of today's pay reads the database's own clock. It gets the same date.
db = ActiveRecord::Base.connection
view = db.select_value("SELECT pg_get_viewdef('current_salaries')")
abort "current_salaries no longer reads now(): update e2e/server.ru" unless view.include?("now()")
db.execute("CREATE OR REPLACE VIEW current_salaries WITH (security_invoker='true') AS " +
           view.gsub("now()", "'2026-12-23 10:00:00+05:30'::timestamp with time zone"))

map "/e2e/reset" do
  run lambda { |env|
    next [ 405, {}, [] ] unless env["REQUEST_METHOD"] == "POST"

    Rails.application.executor.wrap do
      ReferenceData.load!(countries: PlayPeople::COUNTRIES, departments: PlayPeople::DEPARTMENTS)
      SampleData.generate!(people: PlayPeople::LIST, cycles_from: PlayPeople::CYCLES_FROM, cycles: env["QUERY_STRING"] != "cycles=none")
    end
    [ 204, {}, [] ]
  }
end

run Rails.application
