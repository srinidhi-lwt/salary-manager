# How AI was used

The code, tests and docs in this repository were written with Claude Code. Its commits say so (`Co-Authored-By`).

## How the work was checked

- Tests for the pay rules, the API and the screens, run before commits.
- Two publishes of the same cycle sent at the same moment, on 10,000 employees: one went through, the other was refused, and each employee got one line.
- The whole flow in a real browser, with the app in production mode: record a pay change, set rules, review, publish.
- Rubocop, oxlint, the TypeScript compiler, Brakeman and bundler-audit.

## Problems found or avoided

Some of these were spotted before the code was written here, others by the checks above.

| Problem | How it is handled |
|---|---|
| Two pay changes in the same second could together pass 30% | The employee is locked before the rules are checked |
| A published cycle's page would change when someone resigns later | It is read from what was saved |
| A form without cents would change the pay when only a job title is fixed | Cents are kept, with a button to keep the same pay |
| A draft cycle's review could show old numbers after a pay or rule change | Saving either refreshes every screen |
| A few early test commits went in with a broken factory file | Fixed in `821cd6c`; commits now stop when a test fails |
| Two gems had known security problems | Updated |
| The employee page was too wide on a phone | Its table scrolls on its own |
