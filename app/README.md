# App

## `console/index.html` — the Committee console (current, live)

A copy of the live claude.ai artifact (version `1795029048-b652`, 2 Dec 2026).
It is a single HTML file with no build step.

**How it runs today.** It only works when opened as an artifact on claude.ai, because it
uses the artifact runtime (`window.claude.use(...)`) for:

| Capability | Used for |
|---|---|
| `db` | The app's own database: collections `applicants`, `loans`, `payments`, `investors`, `contributions`, `mentors`, `checkins`, `decisions`, `form`, and the doc `settings/main` |
| `mcp` → Google Sheets (`get_values`, `update_values`) | Import/export with the *DE SACCO Database* sheet and the application form responses |
| `sample` | Claude writes the applicant one-pager |
| `downloads` | CSV exports and the one-pager download |
| `user` | Who is viewing |

Opening the file locally shows "The database is not available" — that is expected.

**Editing it.** Change the file here, review it in a pull request, then publish it to the
artifact (ask Claude to publish `app/console/index.html` to the artifact URL). Always
pull the latest artifact version into the repo first, so nobody's work is overwritten.

## Moving to Supabase

The plan is to replace the artifact `db` calls with the Supabase client:

| Console today | Supabase |
|---|---|
| `db.collection("applicants")` etc. | tables of the same name in `supabase/migrations/*_core_schema.sql` |
| `recompute()` in the page (expected, repaid, arrears, status) | the `loan_book` view, so every screen and report uses the same numbers |
| `settings/main` doc | `settings` table (key/value) |
| `form` collection | `form_responses` table |
| "Recorded by" text box | the signed-in user (`auth.uid()`), written to `audit_log` automatically |

Column names are the Sheet headers in `snake_case`; see `docs/data-model.md`.

The earlier demo prototype (dummy data, bundled HTML) is not kept here. It is still
in the artifact's version history on claude.ai if anyone needs it.
