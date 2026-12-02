-- D.E. SACCO — core schema
-- Mirrors the "DE SACCO Database" Google Sheet and the Committee console's collections,
-- so existing records can be imported 1:1. Column names are the sheet headers in snake_case
-- (see docs/data-model.md). Money is KSh unless the column says otherwise.

-- ─────────────────────────────────────────────────────────────
-- People who can sign in, and what they may do
-- ─────────────────────────────────────────────────────────────
create table public.committee_members (
  user_id     uuid primary key references auth.users (id) on delete cascade,
  full_name   text not null,
  role        text not null check (role in ('chair', 'treasurer', 'committee', 'mentor', 'viewer')),
  created_at  timestamptz not null default now()
);

comment on table public.committee_members is
  'Signed-in users and their role. Add a row after inviting someone in Supabase Auth.';

-- Anyone listed may read; chair/treasurer/committee may write.
create or replace function public.is_member()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.committee_members where user_id = auth.uid());
$$;

create or replace function public.is_committee()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.committee_members
    where user_id = auth.uid() and role in ('chair', 'treasurer', 'committee')
  );
$$;

create or replace function public.is_chair()
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (
    select 1 from public.committee_members
    where user_id = auth.uid() and role = 'chair'
  );
$$;

-- ─────────────────────────────────────────────────────────────
-- Sheet: Mentors
-- ─────────────────────────────────────────────────────────────
create table public.mentors (
  short_name  text primary key,
  full_name   text,
  role        text,
  phone       text,
  user_id     uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

-- ─────────────────────────────────────────────────────────────
-- Sheet: Applicants
-- ─────────────────────────────────────────────────────────────
create table public.applicants (
  des_nr          text primary key check (des_nr ~ '^DES-'),
  name            text not null,
  business        text,
  sector          text,
  location        text,
  phone_mpesa     text,
  id_number       text,          -- personal data: never export outside the committee
  email           text,
  requested_kes   numeric(12, 2) check (requested_kes is null or requested_kes >= 0),
  status          text not null default 'Pending'
                  check (status in ('Pending', 'Under review', 'Accepted', 'Rejected', 'Withdrawn', 'Active', 'Repaid')),
  applied         date,
  decision_date   date,
  mentor          text references public.mentors (short_name) on update cascade on delete set null,
  source          text,
  notes           text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

create index applicants_phone_idx on public.applicants (right(regexp_replace(coalesce(phone_mpesa, ''), '\D', '', 'g'), 9));

-- ─────────────────────────────────────────────────────────────
-- Sheet: Loans  (terms live on the loan, as in the signed agreement)
-- ─────────────────────────────────────────────────────────────
create table public.loans (
  loan_id                text primary key check (loan_id ~ '^L-'),
  des_nr                 text not null references public.applicants (des_nr) on update cascade on delete restrict,
  mentor                 text references public.mentors (short_name) on update cascade on delete set null,
  investment_item        text,
  category               text,
  amount_kes             numeric(12, 2) check (amount_kes is null or amount_kes > 0),   -- null = "Pending data"
  start_month            date check (start_month is null or extract(day from start_month) = 1),
  grace_months           integer not null default 1 check (grace_months between 0 and 24),
  term_months            integer check (term_months is null or term_months between 1 and 120),
  monthly_payment_kes    numeric(12, 2) check (monthly_payment_kes is null or monthly_payment_kes > 0),
  notes                  text,
  created_at             timestamptz not null default now(),
  updated_at             timestamptz not null default now()
);

create index loans_des_nr_idx on public.loans (des_nr);

-- ─────────────────────────────────────────────────────────────
-- Sheet: Payments
-- ─────────────────────────────────────────────────────────────
create table public.payments (
  id               uuid primary key default gen_random_uuid(),
  paid_on          date not null,
  mpesa_code       text,
  amount_kes       numeric(12, 2) not null check (amount_kes > 0),
  from_phone       text,
  loan_id          text references public.loans (loan_id) on update cascade on delete restrict,
  source           text not null default 'M-PESA SACCO'
                   check (source in ('M-PESA SACCO', 'M-PESA other number', 'Cash', 'Bank', 'Opening balance')),
  recorded_by      text,
  statement_file   text,
  note             text,
  created_by       uuid default auth.uid() references auth.users (id) on delete set null,
  created_at       timestamptz not null default now()
);

-- The same M-PESA transaction can never be recorded twice.
create unique index payments_mpesa_code_key
  on public.payments (upper(mpesa_code))
  where mpesa_code is not null and mpesa_code <> '';

create index payments_loan_idx on public.payments (loan_id, paid_on);

-- ─────────────────────────────────────────────────────────────
-- Sheets: Investors, Contributions
-- ─────────────────────────────────────────────────────────────
create table public.investors (
  investor_id               text primary key,
  first_name                text,
  surname                   text,
  type                      text,
  tier                      text,
  introduced_by             text,
  monthly_commitment_kes    numeric(12, 2) check (monthly_commitment_kes is null or monthly_commitment_kes >= 0),
  start_date                date,
  active                    boolean not null default true,
  notes                     text,
  created_at                timestamptz not null default now(),
  updated_at                timestamptz not null default now()
);

create table public.contributions (
  id               uuid primary key default gen_random_uuid(),
  contributed_on   date not null,
  investor_id      text not null references public.investors (investor_id) on update cascade on delete restrict,
  amount           numeric(12, 2) not null check (amount > 0),
  currency         text not null default 'KES' check (currency in ('KES', 'EUR')),
  amount_kes       numeric(12, 2) not null check (amount_kes > 0),   -- converted at the rate on the day
  method           text check (method in ('Bank', 'M-PESA', 'Cash', 'Other')),
  note             text,
  created_by       uuid default auth.uid() references auth.users (id) on delete set null,
  created_at       timestamptz not null default now()
);

-- ─────────────────────────────────────────────────────────────
-- Sheets: Check-ins, Decisions, Settings; Google Form responses
-- ─────────────────────────────────────────────────────────────
create table public.checkins (
  id            uuid primary key default gen_random_uuid(),
  checked_on    date not null,
  loan_id       text not null references public.loans (loan_id) on update cascade on delete restrict,
  mentor        text references public.mentors (short_name) on update cascade on delete set null,
  note          text not null,
  next_action   text,
  created_by    uuid default auth.uid() references auth.users (id) on delete set null,
  created_at    timestamptz not null default now()
);

create table public.decisions (
  id            uuid primary key default gen_random_uuid(),
  decided_on    date not null default current_date,
  des_nr        text not null references public.applicants (des_nr) on update cascade on delete restrict,
  outcome       text not null check (outcome in ('Funded', 'Funded with changes', 'Sent back', 'Declined')),
  amount_kes    numeric(12, 2) check (amount_kes is null or amount_kes >= 0),
  terms         text,
  votes         text,          -- free text today; structured votes arrive in the lending-workflow migration
  recorded_by   text,
  note          text,
  created_by    uuid default auth.uid() references auth.users (id) on delete set null,
  created_at    timestamptz not null default now()
);

create table public.settings (
  key          text primary key,
  value        text,
  updated_at   timestamptz not null default now()
);

create table public.form_responses (
  row_number    integer primary key,            -- row in 'Form Responses 1'
  answers       jsonb not null,                 -- the raw row, as in the console's `form` collection
  imported_at   timestamptz not null default now()
);

-- ─────────────────────────────────────────────────────────────
-- Audit log: every insert/update/delete, who did it, before and after
-- ─────────────────────────────────────────────────────────────
create table public.audit_log (
  id          bigint generated always as identity primary key,
  at          timestamptz not null default now(),
  actor       uuid default auth.uid(),
  table_name  text not null,
  action      text not null check (action in ('INSERT', 'UPDATE', 'DELETE')),
  old_row     jsonb,
  new_row     jsonb
);

create or replace function public.audit_row()
returns trigger
language plpgsql security definer set search_path = public
as $$
begin
  insert into public.audit_log (table_name, action, old_row, new_row)
  values (
    tg_table_name,
    tg_op,
    case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end,
    case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end
  );
  return coalesce(new, old);
end;
$$;

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- The audit log itself can never be changed.
create or replace function public.forbid_change()
returns trigger
language plpgsql
as $$
begin
  raise exception '% is append-only', tg_table_name;
end;
$$;

create trigger audit_log_no_update before update or delete on public.audit_log
  for each row execute function public.forbid_change();

do $$
declare
  t text;
begin
  foreach t in array array['mentors', 'applicants', 'loans', 'payments', 'investors', 'contributions',
                           'checkins', 'decisions', 'settings', 'form_responses', 'committee_members']
  loop
    execute format('create trigger %I after insert or update or delete on public.%I
                    for each row execute function public.audit_row()', t || '_audit', t);
  end loop;

  foreach t in array array['mentors', 'applicants', 'loans', 'investors', 'settings']
  loop
    execute format('create trigger %I before update on public.%I
                    for each row execute function public.touch_updated_at()', t || '_touch', t);
  end loop;
end;
$$;

-- ─────────────────────────────────────────────────────────────
-- Loan book: the numbers the console's recompute() works out, in one place
-- ─────────────────────────────────────────────────────────────
create or replace view public.loan_book
with (security_invoker = true)
as
with paid as (
  select loan_id, sum(amount_kes) as actual_repaid_kes
  from public.payments
  where loan_id is not null
  group by loan_id
),
base as (
  select
    l.*,
    a.name,
    coalesce(p.actual_repaid_kes, 0) as actual_repaid_kes,
    case
      when l.start_month is null or l.term_months is null then null
      else greatest(0, least(
        l.term_months,
        ((extract(year from current_date) - extract(year from l.start_month)) * 12
          + extract(month from current_date) - extract(month from l.start_month) + 1)::int
          - l.grace_months
      ))
    end as expected_payments_to_date
  from public.loans l
  left join public.applicants a on a.des_nr = l.des_nr
  left join paid p on p.loan_id = l.loan_id
),
calc as (
  select
    b.*,
    case when b.expected_payments_to_date is null then null
         else least(b.amount_kes, b.expected_payments_to_date * coalesce(b.monthly_payment_kes, 0))
    end as expected_repaid_kes,
    case when b.amount_kes is null then null else b.amount_kes - b.actual_repaid_kes end as outstanding_kes
  from base b
),
arrears as (
  select
    c.*,
    case when c.expected_repaid_kes is null then null
         else greatest(0, c.expected_repaid_kes - c.actual_repaid_kes)
    end as arrears_kes
  from calc c
)
select
  r.*,
  case when r.expected_repaid_kes is null or r.expected_repaid_kes = 0 then null
       else round(r.actual_repaid_kes / r.expected_repaid_kes, 4)
  end as repayment_rate,
  case
    when r.amount_kes is null                                     then 'Pending data'
    when r.actual_repaid_kes >= r.amount_kes                      then 'Repaid'
    when r.expected_payments_to_date is null                      then 'Terms missing'
    when r.expected_payments_to_date = 0                          then 'Not started'
    when r.arrears_kes = 0                                        then 'On track'
    when r.arrears_kes <= coalesce(r.monthly_payment_kes, 0)      then 'Lagging'
    else 'Arrears'
  end as status
from arrears r;

comment on view public.loan_book is
  'One row per loan with repaid, outstanding, arrears and status derived from payments. Same rules as the Committee console.';

-- ─────────────────────────────────────────────────────────────
-- Row-level security: nothing is readable without a committee_members row
-- ─────────────────────────────────────────────────────────────
do $$
declare
  t text;
begin
  foreach t in array array['mentors', 'applicants', 'loans', 'payments', 'investors', 'contributions',
                           'checkins', 'decisions', 'settings', 'form_responses']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_member())', t || '_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (public.is_committee())', t || '_insert', t);
    execute format('create policy %I on public.%I for update to authenticated using (public.is_committee()) with check (public.is_committee())', t || '_update', t);
    execute format('create policy %I on public.%I for delete to authenticated using (public.is_chair())', t || '_delete', t);
  end loop;
end;
$$;

alter table public.committee_members enable row level security;
create policy committee_members_read on public.committee_members
  for select to authenticated using (public.is_member());
create policy committee_members_manage on public.committee_members
  for all to authenticated using (public.is_chair()) with check (public.is_chair());

alter table public.audit_log enable row level security;
create policy audit_log_read on public.audit_log
  for select to authenticated using (public.is_committee());
-- No insert policy: rows are written only by the audit_row() trigger.

-- Mentors may log check-ins for their own borrowers.
create policy checkins_insert_mentor on public.checkins
  for insert to authenticated
  with check (
    exists (select 1 from public.mentors m where m.short_name = checkins.mentor and m.user_id = auth.uid())
  );
