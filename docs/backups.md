# Backups

The Supabase free tier has no automatic backups, so `.github/workflows/backup.yml`
makes one every night:

1. `pg_dump` of the whole database (tables, views, functions, data).
2. Encrypted with [age](https://github.com/FiloSottile/age), so a leaked Drive folder reveals nothing.
3. Uploaded to Google Drive: `daily/` keeps 30 days, `monthly/` keeps the copy from the 1st of each month.

Until the four secrets below are set, the workflow skips itself instead of failing.

## One-time setup

1. **Encryption key** (on one trusted computer):
   ```bash
   age-keygen -o age-key.txt
   ```
   The line starting `# public key: age1…` is the public key. Store `age-key.txt` (the private key)
   in a password manager, held by two committee members. Never upload it to GitHub or Drive.
2. **Drive folder**: create a folder such as `DE SACCO / Backups` and copy its ID from the URL.
3. **Drive access**: on a computer with [rclone](https://rclone.org), run `rclone config`, add a `drive`
   remote with scope `drive.file`, sign in with the Google account that owns the folder, then copy the
   `token = {...}` JSON from the rclone config file.
   (Google service accounts cannot store files in a normal My Drive; use a personal token, or a Shared Drive.)
4. **Database URL**: Supabase → Connect → **Session pooler** connection string (the direct address is IPv6-only
   on the free tier and may not be reachable from GitHub).
5. In GitHub → repository **Settings → Secrets and variables → Actions**, add:
   `SUPABASE_DB_URL`, `AGE_PUBLIC_KEY`, `GDRIVE_TOKEN`, `GDRIVE_FOLDER_ID`.
6. Run it once by hand: **Actions → nightly-backup → Run workflow**, and check a file appears in Drive.

## Files (photos, IDs, agreements)

`pg_dump` does not include Supabase Storage. When files move into Storage, add a step that copies the
buckets with rclone's S3 backend (Supabase → Storage → S3 connection), encrypted the same way.

## Restore test (every quarter)

1. Create a spare free Supabase project.
2. Download the latest `.dump.age`, then:
   ```bash
   age -d -i age-key.txt -o db.dump desacco-YYYY-MM-DD.dump.age
   ```
   ```bash
   pg_restore --no-owner --no-privileges --dbname "<spare project session-pooler URL>" db.dump
   ```
3. Compare total lent, total repaid and number of loans with the live app. Write the result in the minutes.
4. Delete `db.dump` and the spare project afterwards.
