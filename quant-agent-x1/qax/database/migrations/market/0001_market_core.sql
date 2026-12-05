CREATE TABLE bars (
  symbol TEXT NOT NULL,
  tf TEXT NOT NULL,
  ts INTEGER NOT NULL,                -- bar open time, epoch ms UTC
  bo REAL, bh REAL, bl REAL, bc REAL, -- bid OHLC (basis = 'bid_ask')
  ao REAL, ah REAL, al REAL, ac REAL, -- ask OHLC (basis = 'bid_ask')
  mo REAL, mh REAL, ml REAL, mc REAL, -- mid OHLC (basis = 'mid', e.g. Twelve Data)
  basis TEXT NOT NULL CHECK (basis IN ('bid_ask','mid')),
  source TEXT NOT NULL,
  flags INTEGER NOT NULL DEFAULT 0,   -- 1 outlier, 2 zero range, 8 wide spread
  ingest_run INTEGER NOT NULL,
  PRIMARY KEY (symbol, tf, ts),
  CHECK ((basis = 'bid_ask' AND bc IS NOT NULL AND ac IS NOT NULL AND mc IS NULL)
      OR (basis = 'mid' AND mc IS NOT NULL AND bc IS NULL AND ac IS NULL))
) WITHOUT ROWID;
CREATE TABLE ingest_runs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  source TEXT NOT NULL,
  started_at INTEGER NOT NULL,
  finished_at INTEGER,
  status TEXT NOT NULL DEFAULT 'running',
  params TEXT,
  rows_seen INTEGER DEFAULT 0,
  inserted INTEGER DEFAULT 0,
  identical_duplicates INTEGER DEFAULT 0,
  conflicts INTEGER DEFAULT 0,
  rejected INTEGER DEFAULT 0,
  flagged INTEGER DEFAULT 0,
  note TEXT
);
CREATE TABLE bar_issues (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  ingest_run INTEGER NOT NULL REFERENCES ingest_runs(id),
  symbol TEXT NOT NULL,
  tf TEXT NOT NULL,
  ts INTEGER NOT NULL,
  source TEXT NOT NULL,
  severity TEXT NOT NULL CHECK (severity IN ('rejected','flag','conflict')),
  kind TEXT NOT NULL,
  detail TEXT
);
CREATE INDEX idx_bar_issues_ts ON bar_issues(symbol, tf, ts);
CREATE TABLE provider_fetch_log (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  provider TEXT NOT NULL,
  endpoint TEXT NOT NULL,
  params TEXT,                        -- never contains credentials
  http_status INTEGER,
  rows INTEGER,
  error TEXT,
  at INTEGER NOT NULL,
  duration_ms INTEGER
);
CREATE TABLE spread_model (
  model_id TEXT NOT NULL,
  symbol TEXT NOT NULL,
  hour_utc INTEGER NOT NULL CHECK (hour_utc BETWEEN 0 AND 23),
  q_normal REAL NOT NULL,
  q_conservative REAL NOT NULL,
  n INTEGER NOT NULL,
  fitted_at INTEGER NOT NULL,
  data_from INTEGER NOT NULL,
  data_to INTEGER NOT NULL,
  PRIMARY KEY (model_id, hour_utc)
);
CREATE TABLE crosschecks (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  at INTEGER NOT NULL,
  reference_source TEXT NOT NULL,
  other_source TEXT NOT NULL,
  tf TEXT NOT NULL,
  from_ts INTEGER NOT NULL,
  to_ts INTEGER NOT NULL,
  result TEXT NOT NULL
);
CREATE TABLE system_events (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  at INTEGER NOT NULL,
  component TEXT NOT NULL,
  level TEXT NOT NULL,
  message TEXT NOT NULL
)
