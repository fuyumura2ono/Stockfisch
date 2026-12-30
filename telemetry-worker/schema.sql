CREATE TABLE IF NOT EXISTS installs (
  id TEXT PRIMARY KEY,
  first_seen INTEGER NOT NULL,
  last_seen INTEGER NOT NULL,
  version TEXT NOT NULL DEFAULT ''
);

CREATE INDEX IF NOT EXISTS idx_installs_last_seen ON installs(last_seen);
