# ACME Salary Manager

A web app for an HR Manager to manage pay for 10,000 employees in six countries, and answer how the company pays them.

**Try it:** https://salary-manager-orcin-theta.vercel.app (sample employees only)

## What you can do

- **Overview**: active employees month by month, and pay by country, department, job and time at ACME
- **Employees & salaries**: find anyone, see their pay history, record a pay change, or add RSUs or variable pay
- **Appraisal cycles**: set raises by rating, review them, and publish them all at once
- **Pay changes**: every raise, promotion, correction, RSU grant and variable pay, with filters
- **Download to Excel** from the lists

**No login, on purpose.** There is one user and only made-up data. Anyone with the link can change the sample data. Login is needed before real salaries go in.

## How it works

All employees are made up.

### Once a year: the appraisal cycle

**1. Who is considered.** Ratings arrive, and the app works out who is in this year's cycle. Contractors are in it too, but get the raise only: no promotion, RSUs or variable pay.

![Cycle page with counts of employees in the cycle, promoted, left out and contractors](docs/images/who-is-in-the-cycle.png)

**2. Set the default rules.** One raise for each rating, in every country and department. Promoted employees get a little more.

![Default raise for each rating from 6 to 10](docs/images/default-rules.png)

**3. Override a rule.** HR can change the default for one country, or for some of its departments. Here, for rating 9, India gets 16% instead of 14%, and Engineering in India gets 20%.

![India tab with 16% for rating 9 and an override for Engineering](docs/images/override-a-rule.png)

**4. Add variable pay and RSUs.** Set for one country, because each country has its own money. Variable pay is paid once. RSUs add up.

![An employee rated 9 gets a 20% raise, new RSUs and variable pay](docs/images/variable-pay-and-rsus.png)

**5. Review.** HR sees every raise before any pay changes.

![Review page with totals now and after, and each employee's raise](docs/images/review.png)

**6. Publish.** Everyone gets their raise together. If something fails, nobody does.

<img src="docs/images/publish.png" width="440" alt="Pop-up asking HR to confirm publishing">

**7. See who got what.** After publishing, this page can't be changed. New pay starts on 1 April.

![Published pay changes, read only](docs/images/who-got-what.png)

### Every day

**See the whole company.** How many employees there are, and how they are paid.

![Overview with active employees by month and pay by country](docs/images/overview.png)

**Find any employee.** Search or filter, for example everyone with RSUs, then download to Excel.

![List of employees with their salaries](docs/images/employees.png)

**See how pay has grown.** Every raise and promotion is kept. Nothing is erased.

![One employee with a pay chart and pay history](docs/images/one-employee.png)

## Run it yourself

You need Ruby 4.0.10, Node 22 and Postgres running locally.

```sh
# The API, on port 3000. The first db:prepare also loads the 10,000 employees.
cd backend
bundle install
bin/rails db:prepare
bin/rails server

# The screens, on http://localhost:5173, in a second terminal
cd frontend
npm ci
npm run dev
```

To start over with fresh sample data, run `bin/rails db:seed` in `backend/`. It **replaces** all employees and pay. `SEED_SET=play bin/rails db:seed` loads 20 hand-picked employees instead, which is easier to check by hand.

## Tests

```sh
cd backend && bin/ci
cd frontend && npm test && npm run lint && npm run build
```

GitHub runs the same checks on every push.

The whole appraisal in a real browser: plan, set rules, override, import into a country, review, publish, and what contractors get.

```sh
cd e2e && npm install && npx playwright install chromium
npm test          # all 12, about 20 seconds
npm run watch     # the same in a browser window you can follow
npm run ui        # pick tests and step through them
```

They need `npm install` done in `frontend` too. They use a database of their own, `salary_manager_e2e`, made and emptied by the tests, and refuse any other.

Every test runs at the same fixed moment, 23 Dec 2026, so the result doesn't depend on the day, the time zone or the order. The database's clock follows it too (`backend/spec/support/fixed_clock.rb`).

## Read more

- [Requirements](docs/01-requirements.md): goal, scope, what's left out and why
- [Design notes](docs/02-design.md): diagrams, decisions and their cost, pay rules, speed
- [How AI was used](docs/03-working-with-ai.md)
- [Demo script](docs/04-demo-script.md)

## Built with

Rails 8.1 (API) · React 19, TypeScript, Mantine · Postgres · one container (`Dockerfile`)
