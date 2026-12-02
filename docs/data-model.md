# Data model

The Supabase tables mirror the tabs of the **DE SACCO Database** Google Sheet and the
Committee console's collections, so records can move between them without reshaping.
Column names are the sheet headers in `snake_case`.

| Sheet tab / console collection | Table | Key | Notes |
|---|---|---|---|
| Applicants / `applicants` | `applicants` | `des_nr` (`DES-…`) | Status: Pending, Under review, Accepted, Rejected, Withdrawn, Active, Repaid |
| Loans / `loans` | `loans` | `loan_id` (`L-…`) | Terms live on the loan: amount, start month (1st of month), grace, term, monthly |
| Payments / `payments` | `payments` | uuid | `mpesa_code` is unique (case-insensitive), so a transaction cannot be counted twice |
| Investors / `investors` | `investors` | `investor_id` | |
| Contributions / `contributions` | `contributions` | uuid | `amount` + `currency`, and `amount_kes` at the rate of the day |
| Mentors / `mentors` | `mentors` | `short_name` | `user_id` links a mentor to their sign-in |
| Check-ins / `checkins` | `checkins` | uuid | |
| Decisions / `decisions` | `decisions` | uuid | Outcome: Funded, Funded with changes, Sent back, Declined |
| Settings / `settings/main` | `settings` | `key` | Same keys as the console's Sheet sync tab |
| Form Responses 1 / `form` | `form_responses` | `row_number` | Raw form row as JSON |

## Column mapping

| Sheet header | Column |
|---|---|
| DES-nr | `des_nr` |
| Phone (M-PESA) | `phone_mpesa` |
| ID number | `id_number` |
| Requested (KES) | `requested_kes` |
| Decision date | `decision_date` |
| Loan ID | `loan_id` |
| Investment item | `investment_item` |
| Amount (KES) | `amount_kes` |
| Start month | `start_month` |
| Grace (months) | `grace_months` |
| Term (months) | `term_months` |
| Monthly payment (KES) | `monthly_payment_kes` |
| Date (Payments) | `paid_on` |
| M-PESA code | `mpesa_code` |
| From phone | `from_phone` |
| Recorded by | `recorded_by` |
| Statement file | `statement_file` |
| Monthly commitment (KES) | `monthly_commitment_kes` |
| Date (Contributions) | `contributed_on` |
| Date (Check-ins) | `checked_on` |
| Next action | `next_action` |
| Date (Decisions) | `decided_on` |

## Calculated, never typed

`loan_book` (a view) works out, per loan: expected payments to date, expected repaid,
actual repaid, outstanding, arrears, repayment rate and status. The rules are the ones in
the console's `recompute()`:

| Status | When |
|---|---|
| Pending data | no amount |
| Repaid | paid ≥ amount |
| Terms missing | no start month or term |
| Not started | still in grace |
| On track | no arrears |
| Lagging | arrears up to one monthly payment |
| Arrears | more than one monthly payment behind |

Portfolio at risk = outstanding of Lagging + Arrears loans ÷ total outstanding. Grace is not counted.

## Added by the lending workflow (step 4)

`meetings`, `votes`, `schedule_instalments`, `disbursements`, plus `meeting_id` and
`locked_at` on `decisions`. Functions: `close_decision(id)` and `generate_schedule(loan_id, due_day)`.

## Security

* Row-level security is on for every table. Nothing is visible without a row in
  `committee_members` (roles: chair, treasurer, committee, mentor, viewer).
* Committee roles write; only the chair deletes; mentors can log check-ins for their own borrowers.
* `audit_log` records every insert, update and delete with who did it, and cannot be edited.
* `id_number` and phone numbers are personal data under Kenya's Data Protection Act 2019:
  keep them out of exports that leave the committee.
