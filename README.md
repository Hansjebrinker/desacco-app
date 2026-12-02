# D.E. SACCO app

Zero-interest lending for small traders in Kenya: applications, committee decisions,
loans, M-PESA repayments, mentors and investors.

```
app/console/index.html     Committee console — the live app (a claude.ai artifact today)
supabase/migrations/       Database: tables, rules, security (applied to Supabase from main)
supabase/seed.sql          Made-up test data for local development
supabase/config.toml       Local Supabase settings
.github/workflows/         Nightly encrypted database backup to Google Drive
docs/                      Data model, backups, build plans
```

## Where things stand

* **Live app:** the Committee console on claude.ai, storing its data in the artifact's own
  database and syncing with the *DE SACCO Database* Google Sheet. See `app/README.md`.
* **Supabase:** schema ready in `supabase/migrations/`, matching the sheet column for column.
  Not yet holding real data; the console still uses the artifact database.
* **Next:** import the sheet into Supabase, then point the console at Supabase instead of the
  artifact database (see the table in `app/README.md`).

## First-time setup

### 1. Get the code (GitHub Desktop)

1. Install GitHub Desktop and sign in with your GitHub account.
2. **File → Clone repository → `Hansjebrinker/desacco-app`**.
3. Make your changes on a **branch** (Current branch → New branch), commit, and
   **Publish branch** → **Create Pull Request**. Someone else reviews before it goes into `main`.

### 2. Supabase ↔ GitHub

Supabase → **Project Settings → Integrations → GitHub**:

* Repository: `Hansjebrinker/desacco-app`
* Supabase directory: `supabase`
* Production branch: `main`

Migrations merged into `main` are applied to the Supabase project automatically.
**Never edit a migration that has already been merged** — add a new one instead.

### 3. Local development (developers)

Needs Docker Desktop and the Supabase CLI.

```bash
supabase start
```

```bash
supabase db reset
```

`db reset` rebuilds the local database from the migrations plus `seed.sql`. Studio runs at
http://127.0.0.1:54323.

New database change:

```bash
supabase migration new describe_the_change
```

Write the SQL in the new file, run `supabase db reset` to test, then open a pull request.

### 4. Giving someone access to the data

1. Supabase → Authentication → **Invite user** (sign-up is switched off).
2. Add a row to `committee_members` with their `user_id` and role
   (`chair`, `treasurer`, `committee`, `mentor` or `viewer`). Without that row they see nothing.

## Team rules

* **No real borrower data in this repository.** Not in seed files, tests, screenshots or CSVs.
* **No secrets in this repository.** Keys go in `.env` (ignored) or GitHub/Supabase secrets.
  The Supabase *service-role* key never leaves the server side.
* Keep the repository **private**.
* Every change to `main` goes through a pull request.

## Backups

Nightly, encrypted, to Google Drive — set up once, see `docs/backups.md`.
