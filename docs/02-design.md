# Design notes

## How it fits together

```mermaid
flowchart LR
  HR([HR Manager]) --> UI[React screens]
  UI -->|/api| API[Rails API]
  API --> DB[(Postgres)]
  JL[Joining and Leaving] -.->|employees, last working day| DB
  PM[Performance management] -.->|ratings| DB
```

Dotted lines are other ACME systems. Here, sample data and a ratings file stand in for them. Rails also serves the built screens, so there is one address and one container.

## Data

```mermaid
erDiagram
  COUNTRY ||--o{ EMPLOYEE : "works in"
  DEPARTMENT ||--o{ JOB_TITLE : has
  EMPLOYEE ||--o{ SALARY_HISTORY : "is paid"
  JOB_TITLE ||--o{ SALARY_HISTORY : "at the time"
  REVIEW_CYCLE |o--o{ SALARY_HISTORY : "gave the raise"
  USER ||--o{ SALARY_HISTORY : recorded
  REVIEW_CYCLE ||--o{ PERFORMANCE_REVIEW : has
  EMPLOYEE ||--o{ PERFORMANCE_REVIEW : "rated in"
  REVIEW_CYCLE ||--o{ RAISE_RULE_BATCH : "rules applied"
  RAISE_RULE_BATCH ||--o{ RAISE_RULE_LINE : "as typed"
  RAISE_RULE_LINE ||--o{ RAISE_RULE : "worked out"
```

An employee's pay today is their latest `salary_histories` line dated today or earlier. The `current_salaries` view works it out; it is never stored twice.

## Decisions and what they cost

| Decision | Why | Cost |
|---|---|---|
| Pay history, ratings and rules are only added to. Database triggers refuse edits, deletes and back-dated pay lines | An honest record, even against a bug or a direct edit | A mistake needs a correction line |
| Today's pay is worked out from history | Can't disagree with it, and a raise dated 1 April needs no daily job | A slightly harder query |
| Money is exact, to 2 decimals | HR's figures match to the cent | None |
| Each country stays in its own currency | No made-up exchange rate | No company-wide total |
| Recording a change locks the employee, then checks the rules | Two changes in the same second can't add up past 30% | The second one waits a moment |
| Publishing is one transaction, with the cycle locked | All raises or none, never twice. Rules can't change half way | Must stay quick (see Speed) |
| A published cycle is read from what was saved, not worked out again | It stays the same when someone later resigns | Two ways to build one page |
| A 0% raise adds a pay line too | The history shows the cycle covered them | A line where pay didn't change |
| Rules are saved as typed *and* worked out per country, department and rating | Shows who set what, and publishes from plain rows | Two tables |
| Review before publishing, one country and department at a time | 7,000 rows are too many to read at once | More clicks to see everyone |
| Employees who can't be worked out are set aside | One employee shouldn't stop 7,000 raises | HR checks those few by hand |
| Publishing early is a warning, not a block | HR may have a reason | Someone who then resigns keeps the raise on record |
| Rails serves the screens | One address, one thing to deploy | They can't be scaled apart |
| CSV for Excel downloads | Opens in Excel, no extra library | No formatting |

## Pay rules

**Changes HR records**
- Start on the 1st of a month, from 2 months back to 3 ahead, never before the latest line.
- Raises and promotions can add up to 30% in any 12 months. Appraisal raises don't count. A raise that was corrected counts as corrected.
- A correction is within 30% either way, needs a note, and is the only way pay goes down.
- Once a last working day is known, or while a change is upcoming, only a correction is allowed.
- RSUs and variable pay can be added by hand to any employee, contractors too, from this month or up to 2 back. The salary stays the same. Once saved, neither can be taken back.

**Appraisal cycles**
- Run April to March, are published oldest first, and raise pay from the next 1 April.
- No rating counts as 6. A promotion needs 8 or more.
- Contractors get the raise for their rating, country and department, never a promotion, RSUs or variable pay, whatever the ratings file or a rule says. Cycles published before this change stay without them.
- Joined 6 to 12 months before the raise: half. Under 6 months, or leaving within 60 days after it: not in the cycle.
- The default sets the raise and promotion % per rating. A country can change it, and overrides there change it for some departments. The last override wins.
- RSUs and variable pay are amounts in one country's money, so only a country can set them. Neither is part of the salary. RSUs add to what the employee holds; variable pay is for one year.
- Set aside for HR, with no line: already has pay from the raise date, no pay recorded, or promoted past the top title.

## Hosting

One container on Vercel, built from the `Dockerfile`, with the database on Supabase. Both are in Mumbai. Secrets live only in Vercel's settings.

- **Deploy:** `vercel deploy --prod` from the repo root. A push to GitHub doesn't deploy.
- **New tables:** `bin/rails db:migrate`, run from a laptop against Supabase.
- **After setting up a new Supabase database:** check that its `anon` and `authenticated` roles have no rights to the tables. Supabase gave them back once after the migration had taken them away. Row security kept the data hidden meanwhile.

## Speed

Measured on a laptop with 10,000 employees and about 45,000 pay lines:

| What | Time |
|---|---|
| Any page's data | 0.05 to 0.35 s |
| Download every pay change | 1.6 s |
| Publish 7,484 raises | 0.8 s |
| Load the sample data | about 6 s |

Lists are paged and totals are added up in the database. At this size nothing needs a cache or a background job.

## Later

Login first, then uploading Excel files, approvals, and trying out a raise before deciding. The screens load as one file of about 220 KB compressed; splitting it by page would help on a slow connection.
