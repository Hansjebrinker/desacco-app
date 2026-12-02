# Build plan — step 4: from committee decision to loan

**Goal:** a funded application becomes a loan with a fixed repayment schedule. Nothing is
disbursed without a schedule, a quorum vote and a mentor. Every step is recorded and permanent.

**Status:** database part drafted in `supabase/migrations/20261202000002_lending_workflow.sql`.
Screens still to build.

## Flow

```
Application (Pending → Under review)
  → Meeting + votes → close_decision()        decision locked, votes counted
  → Funded / Funded with changes             applicant status = Accepted
  → Loan created with terms (amount, start month, grace, term, monthly)
  → generate_schedule()                      schedule_instalments v1, never edited
  → Disbursement recorded (supplier receipt, witness)
  → loan_book status: Not started → On track / Lagging / Arrears → Repaid
```

## Rules enforced in the database

| Rule | Where |
|---|---|
| One vote per member per decision; conflicts not counted | `votes` primary key, `close_decision()` |
| Vote needs quorum (default 5) and more for than against | `close_decision()` |
| Closed decisions and their votes cannot change | `decisions_lock`, `votes_lock` triggers |
| Schedule rows cannot change; a reschedule adds a new version | `schedule_instalments_no_change` trigger, `current_schedule` view |
| Terms must add up before a schedule is written | `generate_schedule()` |
| Same M-PESA code can never be posted twice | unique index on `payments` |
| Every change has an author and a before/after | `audit_log` triggers |

## Still to build

| # | Deliverable | Effort |
|---|---|---|
| 1 | Committee screens: meeting, vote grid (for / against / abstain / conflict), close vote | 4–5 days |
| 2 | Loan creation from an accepted application, with live schedule preview | 2–3 days |
| 3 | Applicant confirmation of changed terms (in-app or SMS code) | 2 days |
| 4 | "Ready to disburse" checklist: mentor, signed agreement, guarantors, cash after reserve; receipt upload | 3–4 days |
| 5 | Daily job: grace → active, reschedule flow | 2 days |
| 6 | Tests on seed data, then a dry run with the committee | 2–3 days |

## Committee decisions needed first

1. Quorum and majority; remote voting allowed?
2. Who votes: premium contributors, or the full committee?
3. Standard grace period, and the maximum.
4. Due day: always the 20th?
5. Disbursement: always paying the supplier, or M-PESA to the borrower too?
6. Minimum reserve (placeholder KSh 20,000).
7. Mentor cap (4 borrowers?).
