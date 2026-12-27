# Fills the database with the lists HR picks from and sample employees with
# their pay history. Safe to run again: it replaces all employees and pay.
#
#   bin/rails db:seed                                 10,000 employees
#   SEED_EMPLOYEES=500 bin/rails db:seed              fewer
#   SEED_SET=play bin/rails db:seed                   20 hand-picked employees (PlayPeople)
#   SEED_SET=play SEED_CYCLES=none bin/rails db:seed  the same 20 with joining pay only
play = ENV["SEED_SET"] == "play"
lists = play ? { countries: PlayPeople::COUNTRIES, departments: PlayPeople::DEPARTMENTS } : {}
started = Time.current

ReferenceData.load!(**lists)
made = SampleData.generate!(
  count: Integer(ENV.fetch("SEED_EMPLOYEES", 10_000)),
  people: play ? PlayPeople::LIST : nil,
  cycles_from: play ? PlayPeople::CYCLES_FROM : SampleData::CYCLES_FROM,
  cycles: ENV["SEED_CYCLES"] != "none"
)

puts "Seeded #{made.map { |what, count| "#{count} #{what.to_s.humanize(capitalize: false)}" }.to_sentence} in #{(Time.current - started).round(1)}s"
