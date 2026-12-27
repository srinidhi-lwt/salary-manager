# Requirements: ACME Salary Manager

## Goal

ACME's HR team manages pay for 10,000 employees in six countries in Excel. It is slow, easy to get wrong, and makes simple questions hard. This app lets the **HR Manager** manage pay in one place and answer how ACME pays its employees.

**It works if** the HR Manager can find anyone in seconds, change pay safely, and answer these without a pivot table:

- What do we spend on salaries in India? What does a software engineer there earn?
- Which department costs the most? Is the number of employees going up or down?
- Who was promoted in Sales this year? How has this employee's pay grown?

## What this app owns

One thing: **pay**. Who works here, their ratings, and payroll belong to other ACME systems. This app reads from the first two and never edits them.

## In scope

| Feature | Why |
|---|---|
| **Employees**: search, filters, 50 a page | Replaces scrolling a spreadsheet |
| **One employee**: pay history, growth chart, ratings | "How has their pay grown?" |
| **Record a pay change**: raise, promotion or correction, up to 30% in 12 months; or add RSUs or variable pay by hand | Safe changes. Nothing is ever overwritten |
| **Yearly appraisal cycle**: rules by rating, country and team; review; publish | One rule per group, not 10,000 typed raises |
| **Overview**: employees by month; pay by country, department, job and time at ACME | The main question: how do we pay our employees? |
| **Pay changes**: every raise, promotion and correction, with filters | "What was corrected this year?" |
| **Download to Excel** | HR still shares sheets |
| **10,000 sample employees** with realistic pay history | Tried at real size |

## Left out, and why

| Left out | Why |
|---|---|
| **Login and roles** | One user and sample data only. **Needed before real salaries go in** |
| Adding employees, exits, entering ratings | Other systems own them. A second copy would drift |
| Payslips, tax, bank transfers | That is payroll |
| Adding up pay across currencies | Needs an exchange-rate policy. Each country stays in its own money |
| Uploading Excel files | Useful for moving off Excel; next after login |
| Approvals, "what would a 5% raise cost?" | Need more users or a budget process |

## Assumptions

- **Salary** is yearly pay before tax, in the currency of the country the employee works in.
- The HR Manager may see every salary.
- **Variable pay** is for one year. **RSUs** add up: each grant adds to what the employee holds.
- "Today" is India's date.
