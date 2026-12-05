CREATE TABLE IF NOT EXISTS sync_accounts (
  owner TEXT PRIMARY KEY,
  revision INTEGER NOT NULL DEFAULT 0,
  mutation TEXT NOT NULL DEFAULT ''
);
CREATE TABLE IF NOT EXISTS sync_records (
  owner TEXT NOT NULL REFERENCES sync_accounts(owner) ON DELETE CASCADE,
  id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK(kind IN ('users','measurements','goals','fasting_sessions')),
  payload TEXT NOT NULL CHECK(json_valid(payload)),
  PRIMARY KEY(owner,id)
);
CREATE INDEX IF NOT EXISTS sync_records_kind ON sync_records(owner,kind);
