# VScale cloud sync

Local SQLite is authoritative offline. Cloud sync is explicit opt-in and binds the entire local family dataset to one Google subject. It syncs profiles, measurements, goals and fasting sessions, not device MAC addresses, raw BLE packets or Apple Health export state. No Google Drive. No credentials or measurements in application logs. No end-to-end encryption: use Cloudflare D1 platform encryption and account access restrictions.

## Deploy
1. Create D1 database `vscale-db` in the account that owns `alexandrovich.cc` and copy its UUID.
2. Create a Google OAuth **Web application** client ID (server audience) in the same Google Cloud project as the current iOS client. Set repository variable `GOOGLE_SERVER_CLIENT_ID` to that public ID; both iOS and Worker builds use it. Re-sign-in if necessary.
3. In repository Actions variables set `CLOUDFLARE_ACCOUNT_ID` and `VSCALE_D1_DATABASE_ID`. Store a scoped Cloudflare token in environment `vscale-production` secret `CLOUDFLARE_API_TOKEN` (Workers Scripts write, D1 edit, custom domain permissions for the specified zone; no global key).
4. Run Deploy VScale Cloudflare API workflow from the new branch after it is available on the default branch. Alternatively generate equivalent Wrangler configuration locally, run migrations and deploy.
5. Build iPhone IPA again after setting the Google server audience. Settings > Google sign-in > Cloud sync; confirm upload of family profiles. On a new installation sign into the same Google account, enable cloud sync, and restore. Check cloud status.

## Protocol
GET and PUT /v1/sync use HTTPS Bearer Google ID token verified with Google JWKS, audience, issuer and expiry. Owner derived from signed subject only. D1 compare-and-set revision and atomic batch prevent overwrites. Local baseline provides three-way per-record merge, including deletions; concurrent divergent edits halt rather than silently choosing a winner. Different account cannot access the bound local family dataset via sync. Maximum serialized request 1.4 MB; beyond this, sync stops without data loss. Large histories require incremental sync in a future revision. Local clear-history syncs deletions; factory reset disables sync and retains account binding and baseline (enabling again would interpret missing local records as deletes; do not enable after factory reset until reset workflow is reviewed). No background iOS task, foreground timer and measurement-triggered sync only. D1 Time Travel is the recovery mechanism; R2 backup is not configured.

Security: confirm family members' consent before uploading health information. Account holder can disable cloud sync. This version has no per-family-member cloud sharing permissions; all uploaded records belong to the selected account. Never put tokens in source code or chat.
