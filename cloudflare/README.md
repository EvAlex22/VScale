# VScale cloud sync

Local SQLite is authoritative offline. Cloud sync is explicit opt-in and binds the entire local family dataset to one Google subject. It syncs profiles, measurements, goals and fasting sessions, not device MAC addresses, raw BLE packets or Apple Health export state. No Google Drive. No credentials or measurements in application logs. No end-to-end encryption: use Cloudflare D1 platform encryption and account access restrictions.

## Deploy
1. D1 database UUID and Google OAuth server audience are already configured in `config.json`. Both builds read the same public identifiers. Confirm that the Google client is a **Web application** client in the same project as the iOS client. Re-sign-in if necessary.
2. Verify the database belongs to the Cloudflare account that owns `alexandrovich.cc`.
3. The Cloudflare account ID is configured in `config.json`. Store a scoped Cloudflare token as repository Actions secret or environment `vscale-production` secret `CLOUDFLARE_API_TOKEN` (Workers Scripts write, D1 edit, custom domain permissions for the specified zone; no global key).
4. The deploy workflow runs on configuration or workflow changes on `vscale-1.7.0-cloud-ble`. GitHub environment approval may be required. Manual dispatch is available once the workflow is on the default branch. Alternatively generate equivalent Wrangler configuration locally, run migrations and deploy.
5. Build iPhone IPA again after setting the Google server audience. Settings > Google sign-in > Cloud sync; confirm upload of family profiles. On a new installation sign into the same Google account, enable cloud sync, and restore. Check cloud status.

## Protocol
GET and PUT /v1/sync use HTTPS Bearer Google ID token verified with Google JWKS, audience, issuer and expiry. Owner derived from signed subject only. D1 compare-and-set revision and atomic batch prevent overwrites. Local baseline provides three-way per-record merge, including deletions; concurrent divergent edits halt rather than silently choosing a winner. Different account cannot access the bound local family dataset via sync. Maximum serialized request 1.4 MB; beyond this, sync stops without data loss. Large histories require incremental sync in a future revision. Local clear-history syncs deletions; factory reset disables sync, retains account binding and clears the merge baseline so re-enabling can restore cloud history. No background iOS task, foreground timer and measurement-triggered sync only. D1 Time Travel is the recovery mechanism; R2 backup is not configured.

Security: confirm family members' consent before uploading health information. Account holder can disable cloud sync. This version has no per-family-member cloud sharing permissions; all uploaded records belong to the selected account. Never put tokens in source code or chat.
