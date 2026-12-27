module SampleData
  class Generator
    attr_reader :count, :as_of, :cycles

    def initialize(count:, as_of:, random:, people: nil, cycles_from: nil, cycles: true)
      @count = count
      @people = people
      @cycles_from = cycles_from
      @with_cycles = cycles
      @as_of = as_of
      @random = random
      @first_names = read_names("first_names.txt")
      @last_names = read_names("last_names.txt")
      @countries = Country.all.index_by(&:code)
      @job_titles = JobTitle.includes(:department).to_h { |t| [ [ t.department.name, t.level ], t ] }
      @max_level = @job_titles.keys.group_by(&:first).transform_values { |keys| keys.map(&:last).max }
      @recorder_ids = User.order(:id).pluck(:id).presence or raise "Load the users first: ReferenceData.load!"
      # Its own sequence, so who recorded a line never changes the numbers.
      @recorder_random = Random.new(random.seed + 1)
      # The same for contractors' ratings.
      @contractor_random = Random.new(random.seed + 2)
      @rating_ids = RatingLevel.pluck(:score, :id).to_h.presence or raise "Load the rating levels first: ReferenceData.load!"
      @cycles = build_cycles
    end

    # The cycles written. Raises from any other year stay as plain ones.
    def kept_cycles
      return [] unless @with_cycles

      @cycles_from ? cycles.select { |c| c[:starts_on].year >= @cycles_from } : cycles
    end

    # Every row, in memory: [employees, pay lines, reviews]. Writing them in
    # bulk takes seconds, where saving 60,000 records one by one takes minutes.
    def build
      used_emails = Hash.new(0)
      employees = []
      lines = []
      reviews = []

      (1..count).each do |id|
        employee = build_employee(id, used_emails)
        employees << employee
        history, ratings = build_history(employee)
        lines.concat(history)
        reviews.concat(ratings)
      end

      kept = kept_cycles.map { |c| c[:id] }
      reviews.select! { |r| kept.include?(r[:review_cycle_id]) }
      lines.map! do |line|
        next line if line[:review_cycle_id].nil? || kept.include?(line[:review_cycle_id])

        line.merge(review_cycle_id: nil, variable_pay_amount: nil, rsu_amount: nil)
      end
      lines.select! { |line| line[:reason] == "joining" } unless @with_cycles
      [ employees, lines, reviews ]
    end

    # Replaces all employees, pay, cycles, ratings and rules: the one time
    # the only-ever-added tables are emptied.
    def write!
      employees, lines, reviews = build

      ActiveRecord::Base.transaction do
        [ RaiseRule, RaiseRuleLine, RaiseRuleBatch, PerformanceReview, SalaryHistory ].each do |table|
          table.without_guard { table.delete_all }
        end
        Employee.delete_all
        ReviewCycle.delete_all
        reset_id_sequences
        ReviewCycle.insert_all!(kept_cycles) if kept_cycles.any?
        employees.each_slice(BATCH_SIZE) { |batch| Employee.insert_all!(batch) }
        reviews.each_slice(BATCH_SIZE) { |batch| PerformanceReview.insert_all!(batch) }
        lines.each_slice(BATCH_SIZE) { |batch| SalaryHistory.insert_all!(batch) }
        batches, rule_lines, rules = PastRuleSets.new(kept_cycles).build
        RaiseRuleBatch.insert_all!(batches) if batches.any?
        RaiseRuleLine.insert_all!(rule_lines) if rule_lines.any?
        rules.each_slice(BATCH_SIZE) { |batch| RaiseRule.insert_all!(batch) }
        # Rows came with their own ids: the next new row follows the last.
        reset_id_sequences
      end

      { employees: employees.size, salary_lines: lines.size, review_cycles: kept_cycles.size,
        performance_reviews: reviews.size, raise_rule_batches: kept_cycles.count { |c| c[:status] == "published" } }
    end

    private

    def read_names(file)
      File.readlines(NAMES_DIR.join(file), chomp: true).map(&:strip).reject(&:empty?)
    end

    # The listed employee for this id, when there is a list.
    def person(id) = @people&.fetch(id - 1)

    def build_employee(id, used_emails)
      return fixed_employee(id, person(id), used_emails) if person(id)

      first = @first_names.sample(random: @random)
      last = @last_names.sample(random: @random)
      joined_on = pick_joining_date
      # As sent by the Joining and Leaving system: empty while they stay.
      last_working_day = pick_exit_date(joined_on)

      {
        id:,
        full_name: "#{first} #{last}",
        email: unique_email(first, last, used_emails),
        country_id: @countries.fetch(weighted(COUNTRY_WEIGHTS)).id,
        employment_type: @random.rand < CONTRACTOR_SHARE ? "contractor" : "full_time",
        joined_on:,
        last_working_day:
      }
    end

    def fixed_employee(id, person, used_emails)
      first, last = person[:name].rpartition(" ").values_at(0, 2)
      {
        id:, full_name: person[:name], email: unique_email(first, last, used_emails),
        country_id: @countries.fetch(person[:country]).id,
        employment_type: person[:contractor] ? "contractor" : "full_time",
        joined_on: person[:joined_on], last_working_day: person[:last_working_day]
      }
    end

    def unique_email(first, last, used_emails)
      base = "#{first}.#{last}".unicode_normalize(:nfkd).gsub(/[^\x00-\x7F]/, "").downcase.gsub(/[^a-z.]/, "")
      used_emails[base] += 1
      suffix = used_emails[base] == 1 ? "" : used_emails[base].to_s
      "#{base}#{suffix}@acme.example"
    end

    # The company has grown, so later years see more hiring.
    def pick_joining_date
      years = (FIRST_HIRING_YEAR..as_of.year).to_a
      year = weighted(years.each_with_index.to_h { |y, i| [ y, (i + 1)**1.6 ] })
      first_day = Date.new(year, 1, 1)
      last_day = [ Date.new(year, 12, 31), as_of ].min
      first_day + @random.rand(0..[ (last_day - first_day).to_i, 0 ].max)
    end

    def pick_exit_date(joined_on)
      earliest = joined_on + 180
      return nil if earliest >= as_of || @random.rand >= EXIT_SHARE

      earliest + @random.rand(0..(as_of - earliest).to_i)
    end

    # One cycle a year, April to March, from the first hiring year up to the
    # one running on as_of. Past cycles are published (their raise applied on
    # 1 April after they end); the running one is a draft.
    def build_cycles
      (FIRST_HIRING_YEAR..ReviewCycle.year_of(as_of)).each_with_index.map do |year, i|
        raise_on = Date.new(year + 1, 4, 1)
        created_at = Date.new(year, 4, 1).to_time.change(hour: 9)
        {
          id: i + 1,
          name: ReviewCycle.name_for(year),
          starts_on: Date.new(year, 4, 1),
          ends_on: Date.new(year + 1, 3, 31),
          raise_effective_on: raise_on,
          status: raise_on <= as_of ? "published" : "draft",
          created_by_id: @recorder_ids.first,
          created_at:,
          updated_at: created_at
        }
      end
    end

    # Ratings close on 15 March; the running cycle's are in already.
    def rated_on(cycle) = [ cycle[:ends_on] - 16, as_of ].min

    # The joining line, then each cycle in turn:
    #   - full-time employees are rated, and promoted now and then (rated 8+);
    #   - a published cycle gives them the raise for their rating on 1 April
    #     (half in their first year; none under 6 months or on notice);
    #   - contractors are in cycles from the running one on. Before it, their
    #     yearly renewal was a plain annual raise;
    #   - now and then a mid-year raise to keep someone, and a rare typing
    #     mistake fixed two days later; both are corrections.
    # Returns [salary history rows, performance review rows].
    def build_history(employee)
      country = @countries.values.find { |c| c.id == employee[:country_id] }
      person = person(employee[:id])
      department = person ? person[:department] : weighted(DEPARTMENT_WEIGHTS)
      level = person ? person[:level] : [ weighted(STARTING_LEVEL_WEIGHTS), @max_level.fetch(department) ].min
      salary = person ? person[:salary] : band(country.code, department, level)
      contractor = employee[:employment_type] == "contractor"
      joined_on = employee[:joined_on]
      leaves_on = employee[:last_working_day]
      last_day = leaves_on || as_of
      last_promotion = joined_on

      events = [ [ joined_on, "joining", level, salary, nil, nil ] ]
      reviews = []

      cycles.each do |cycle|
        raise_on = cycle[:raise_effective_on]
        rated_on = rated_on(cycle)
        break if rated_on > last_day
        next if joined_on > rated_on

        published = cycle[:status] == "published" && raise_on <= last_day
        settled = raise_on >= joined_on >> 6
        on_notice = leaves_on && leaves_on < raise_on + CycleRoster::NOTICE_DAYS

        if contractor
          if published && settled
            new_salary = exact(salary * @random.rand(1.03..1.11))
            salary = add_raise(events, raise_on, level, salary, new_salary, country, last_day, nil, [])
          elsif cycle[:status] == "draft"
            score = person ? person[:rating] : weighted(RATING_WEIGHTS, @contractor_random)
            reviews << review(cycle, employee, score, false)
          end
        else
          promoted = level < @max_level.fetch(department) && !on_notice &&
                     raise_on >= last_promotion.next_year(YEARS_BETWEEN_PROMOTIONS) && @random.rand < PROMOTION_CHANCE
          score = weighted(promoted ? PROMOTED_RATING_WEIGHTS : RATING_WEIGHTS)
          # A listed employee: their given rating in the running cycle; no
          # promotions before it.
          promoted, score = person[:promoted] || false, person[:rating] if person && cycle[:status] == "draft"
          promoted = false if person && cycle[:status] == "published"
          reviews << review(cycle, employee, score, promoted)

          if published && settled && !on_notice
            percent = PAST_RAISE_PERCENT.fetch(score) + (promoted ? PROMOTION_EXTRA_PERCENT : 0)
            share = raise_on < joined_on.next_year ? 0.5 : 1
            percent *= share
            if percent.positive?
              extras = [ past_amount(PAST_VARIABLE_PAY, score, share, country.code), past_amount(PAST_RSU, score, share, country.code) ]
              new_salary = exact(salary * (100 + percent) / 100.0)
              if promoted
                new_salary = salary + ROUND_TO[country.code] if new_salary <= salary
                level += 1
                events << [ raise_on, "promotion", level, new_salary, nil, cycle[:id], *extras ]
                salary = new_salary
                last_promotion = raise_on
              else
                salary = add_raise(events, raise_on, level, salary, new_salary, country, last_day, cycle[:id], extras)
              end
            end
          end
        end

        extra_raise_day = raise_on >> 6
        if published && settled && @random.rand < EXTRA_RAISE_CHANCE && extra_raise_day <= last_day
          salary = exact(salary * @random.rand(1.06..1.15))
          events << [ extra_raise_day, "correction", level, salary, EXTRA_RAISE_NOTES.sample(random: @random), nil ]
        end
      end

      [ to_lines(employee, country, department, events), reviews ]
    end

    def review(cycle, employee, score, promoted)
      rated_on = rated_on(cycle)
      { review_cycle_id: cycle[:id], employee_id: employee[:id], rating_level_id: @rating_ids.fetch(score),
        promoted:, rated_on:, created_at: rated_on.to_time.change(hour: 10) }
    end

    # An annual raise line (rarely mistyped with an extra zero and fixed by
    # a correction two days later), with its [variable pay, RSUs], if any.
    # Returns the new salary.
    def add_raise(events, day, level, salary, new_salary, country, last_day, cycle_id, extras)
      new_salary = salary + ROUND_TO[country.code] if new_salary <= salary
      if @random.rand < CORRECTION_CHANCE && day + 2 <= last_day
        events << [ day, "annual_raise", level, new_salary * 10, nil, cycle_id, *extras ]
        events << [ day + 2, "correction", level, new_salary,
                    "Fixes the #{day.strftime('%-d %b %Y')} raise: an extra zero was typed", nil ]
      else
        events << [ day, "annual_raise", level, new_salary, nil, cycle_id, *extras ]
      end
      new_salary
    end

    # The variable pay or RSUs past cycles gave: the country's amount for the
    # top rating (half for the newly joined); nil for nothing.
    def past_amount(amounts, score, share, country_code)
      return nil unless score == VARIABLE_PAY_RATING

      exact(amounts.fetch(country_code) * share)
    end

    def to_lines(employee, country, department, events)
      recorders = events.map { @recorder_ids.sample(random: @recorder_random) }

      events.each_with_index.map do |(added_on, reason, level, salary, note, review_cycle_id, variable_pay_amount, rsu_amount), i|
        {
          employee_id: employee[:id],
          country_id: country.id,
          job_title_id: @job_titles.fetch([ department, level ]).id,
          annual_salary: salary,
          currency: country.currency,
          added_on:,
          recorded_by_id: recorders[i],
          reason:,
          note:,
          review_cycle_id:,
          variable_pay_amount:,
          rsu_amount:,
          # Recorded on the day it applies from, as if HR had kept up.
          created_at: added_on.to_time.change(hour: 10)
        }
      end
    end

    def band(country_code, department, level)
      typical = LEVEL_ONE_SALARY.fetch(country_code) * LEVEL_MULTIPLIER.fetch(level) * DEPARTMENT_FACTOR.fetch(department)
      round(typical * @random.rand(0.88..1.12), country_code)
    end

    # Raises, variable pay and RSUs are exact, to 2 decimals: never rounded to
    # a whole unit. Only salaries offered on joining are round numbers.
    def exact(amount) = BigDecimal(amount.to_s).round(2)

    def round(amount, country_code)
      step = ROUND_TO[country_code]
      ((amount / step).round * step).to_i
    end

    def weighted(weights, random = @random)
      target = random.rand * weights.values.sum
      weights.each { |key, weight| return key if (target -= weight) <= 0 }
      weights.keys.last
    end

    # On empty tables the next id is 1, so codes start again from ACM-00001;
    # after loading, it is the one after the last.
    RESEEDED = %w[employees salary_histories review_cycles performance_reviews
                  raise_rule_batches raise_rule_lines raise_rules].freeze

    def reset_id_sequences
      RESEEDED.each { |table| ActiveRecord::Base.connection.reset_pk_sequence!(table) }
    end
  end
end
