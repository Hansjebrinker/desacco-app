-- D.E. SACCO — lending workflow (build plan step 4)
-- Adds meetings, structured votes, locked decisions, fixed repayment schedules and
-- disbursement records on top of the core schema. See docs/build-plan-step-4.md.

-- ─────────────────────────────────────────────────────────────
-- Meetings and votes
-- ─────────────────────────────────────────────────────────────
create table public.meetings (
  id           uuid primary key default gen_random_uuid(),
  held_on      date not null,
  kind         text not null default 'monthly vote' check (kind in ('monthly vote', 'extra')),
  quorum       integer not null default 5 check (quorum > 0),   -- confirm with the committee
  notes        text,
  closed_at    timestamptz,
  created_at   timestamptz not null default now()
);

alter table public.decisions
  add column meeting_id uuid references public.meetings (id) on delete restrict,
  add column locked_at  timestamptz;

create table public.votes (
  decision_id   uuid not null references public.decisions (id) on delete restrict,
  member_id     uuid not null references public.committee_members (user_id) on delete restrict,
  vote          text not null check (vote in ('for', 'against', 'abstain')),
  conflict      boolean not null default false,   -- declared conflict of interest: not counted
  cast_at       timestamptz not null default now(),
  primary key (decision_id, member_id)
);

-- ─────────────────────────────────────────────────────────────
-- Repayment schedules: written once, never edited (a reschedule adds a new version)
-- ─────────────────────────────────────────────────────────────
create table public.schedule_instalments (
  loan_id      text not null references public.loans (loan_id) on update cascade on delete restrict,
  version      integer not null default 1 check (version > 0),
  n            integer not null check (n > 0),
  due_on       date not null,
  amount_kes   numeric(12, 2) not null check (amount_kes > 0),
  created_at   timestamptz not null default now(),
  primary key (loan_id, version, n)
);

create table public.disbursements (
  id             uuid primary key default gen_random_uuid(),
  loan_id        text not null references public.loans (loan_id) on update cascade on delete restrict,
  paid_on        date not null,
  method         text not null check (method in ('Supplier payment', 'M-PESA to borrower', 'Cash', 'Bank')),
  payee          text not null,
  amount_kes     numeric(12, 2) not null check (amount_kes > 0),
  receipt_path   text,        -- path in the private 'receipts' storage bucket
  witnessed_by   text,
  note           text,
  created_by     uuid default auth.uid() references auth.users (id) on delete set null,
  created_at     timestamptz not null default now()
);

-- ─────────────────────────────────────────────────────────────
-- Locks: a closed decision, its votes and every schedule row are permanent
-- ─────────────────────────────────────────────────────────────
create or replace function public.forbid_locked_decision_change()
returns trigger
language plpgsql
as $$
begin
  if old.locked_at is not null then
    raise exception 'Decision % is locked. Record a new decision instead.', old.id;
  end if;
  return coalesce(new, old);
end;
$$;

create trigger decisions_lock before update or delete on public.decisions
  for each row execute function public.forbid_locked_decision_change();

create or replace function public.forbid_vote_change_after_lock()
returns trigger
language plpgsql
as $$
declare
  d uuid;
begin
  if tg_op = 'INSERT' then
    d := new.decision_id;
  else
    d := old.decision_id;
  end if;
  if exists (select 1 from public.decisions where id = d and locked_at is not null) then
    raise exception 'Votes on decision % are locked.', d;
  end if;
  return coalesce(new, old);
end;
$$;

create trigger votes_lock before insert or update or delete on public.votes
  for each row execute function public.forbid_vote_change_after_lock();

create trigger schedule_instalments_no_change before update or delete on public.schedule_instalments
  for each row execute function public.forbid_change();

do $$
declare
  t text;
begin
  foreach t in array array['meetings', 'votes', 'schedule_instalments', 'disbursements']
  loop
    execute format('create trigger %I after insert or update or delete on public.%I
                    for each row execute function public.audit_row()', t || '_audit', t);
  end loop;
end;
$$;

-- ─────────────────────────────────────────────────────────────
-- Close a vote: check quorum and majority, then lock the decision
-- ─────────────────────────────────────────────────────────────
create or replace function public.close_decision(p_decision_id uuid)
returns table (votes_for integer, votes_against integer, abstained integer, conflicted integer, passed boolean)
language plpgsql security definer set search_path = public
as $$
declare
  d        public.decisions%rowtype;
  q        integer;
  v_for    integer;
  v_ag     integer;
  v_ab     integer;
  v_cf     integer;
begin
  if not public.is_committee() then
    raise exception 'Only committee members can close a vote.';
  end if;

  select * into d from public.decisions where id = p_decision_id for update;
  if not found then
    raise exception 'Decision % does not exist.', p_decision_id;
  end if;
  if d.locked_at is not null then
    raise exception 'Decision % is already closed.', p_decision_id;
  end if;

  select coalesce(m.quorum, 5) into q from public.meetings m where m.id = d.meeting_id;
  q := coalesce(q, 5);

  select count(*) filter (where vote = 'for' and not conflict),
         count(*) filter (where vote = 'against' and not conflict),
         count(*) filter (where vote = 'abstain' and not conflict),
         count(*) filter (where conflict)
    into v_for, v_ag, v_ab, v_cf
    from public.votes where decision_id = p_decision_id;

  if v_for + v_ag + v_ab < q then
    raise exception 'No quorum: % counted votes, % needed.', v_for + v_ag + v_ab, q;
  end if;

  update public.decisions
     set locked_at = now(),
         votes = format('%s for · %s against · %s abstain%s', v_for, v_ag, v_ab,
                        case when v_cf > 0 then format(' · %s conflict', v_cf) else '' end)
   where id = p_decision_id;

  return query select v_for, v_ag, v_ab, v_cf, (v_for > v_ag);
end;
$$;

-- ─────────────────────────────────────────────────────────────
-- Write the repayment schedule for a loan from its agreed terms
-- First instalment: start month + grace months, on the due day (clamped to month end).
-- Every instalment is the monthly amount; the last one takes the remainder.
-- ─────────────────────────────────────────────────────────────
create or replace function public.generate_schedule(p_loan_id text, p_due_day integer default 20)
returns setof public.schedule_instalments
language plpgsql security definer set search_path = public
as $$
declare
  l        public.loans%rowtype;
  v        integer;
  i        integer;
  m        date;
  due      date;
  amt      numeric(12, 2);
  last_amt numeric(12, 2);
begin
  if not public.is_committee() then
    raise exception 'Only committee members can set a schedule.';
  end if;
  if p_due_day not between 1 and 31 then
    raise exception 'Due day must be between 1 and 31.';
  end if;

  select * into l from public.loans where loan_id = p_loan_id;
  if not found then
    raise exception 'Loan % does not exist.', p_loan_id;
  end if;
  if l.amount_kes is null or l.start_month is null or l.term_months is null or l.monthly_payment_kes is null then
    raise exception 'Loan % has no complete terms (amount, start month, term, monthly payment).', p_loan_id;
  end if;

  last_amt := l.amount_kes - l.monthly_payment_kes * (l.term_months - 1);
  if last_amt <= 0 or last_amt > l.monthly_payment_kes * 2 then
    raise exception 'Terms do not add up: % × % does not cover %.', l.term_months, l.monthly_payment_kes, l.amount_kes;
  end if;

  select coalesce(max(version), 0) + 1 into v from public.schedule_instalments where loan_id = p_loan_id;

  for i in 1 .. l.term_months loop
    m   := (l.start_month + make_interval(months => l.grace_months + i - 1))::date;
    due := make_date(extract(year from m)::int, extract(month from m)::int,
                     least(p_due_day, extract(day from (m + interval '1 month - 1 day'))::int));
    amt := case when i = l.term_months then last_amt else l.monthly_payment_kes end;
    insert into public.schedule_instalments (loan_id, version, n, due_on, amount_kes)
    values (p_loan_id, v, i, due, amt);
  end loop;

  return query
    select * from public.schedule_instalments where loan_id = p_loan_id and version = v order by n;
end;
$$;

-- The schedule currently in force for each loan.
create or replace view public.current_schedule
with (security_invoker = true)
as
select s.*
from public.schedule_instalments s
join (select loan_id, max(version) as version from public.schedule_instalments group by loan_id) cur
  on cur.loan_id = s.loan_id and cur.version = s.version;

-- ─────────────────────────────────────────────────────────────
-- Row-level security
-- ─────────────────────────────────────────────────────────────
do $$
declare
  t text;
begin
  foreach t in array array['meetings', 'disbursements']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (public.is_member())', t || '_read', t);
    execute format('create policy %I on public.%I for insert to authenticated with check (public.is_committee())', t || '_insert', t);
    execute format('create policy %I on public.%I for update to authenticated using (public.is_committee()) with check (public.is_committee())', t || '_update', t);
  end loop;
end;
$$;

alter table public.votes enable row level security;
create policy votes_read on public.votes
  for select to authenticated using (public.is_member());
-- Each member casts only their own vote.
create policy votes_cast on public.votes
  for insert to authenticated with check (public.is_committee() and member_id = auth.uid());
create policy votes_change_own on public.votes
  for update to authenticated using (member_id = auth.uid()) with check (member_id = auth.uid());

alter table public.schedule_instalments enable row level security;
create policy schedule_read on public.schedule_instalments
  for select to authenticated using (public.is_member());
-- No insert policy: schedules are written only through generate_schedule().
