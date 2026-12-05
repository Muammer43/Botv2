CREATE TABLE research_runs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  kind TEXT NOT NULL,
  phase TEXT NOT NULL CHECK (phase IN ('development','validation','final_test','forward')),
  lock_id TEXT NOT NULL,
  data_from INTEGER,
  data_to INTEGER,
  code_version TEXT NOT NULL,
  params TEXT,
  started_at INTEGER NOT NULL,
  finished_at INTEGER,
  status TEXT NOT NULL DEFAULT 'running',
  n_tests INTEGER
);
CREATE TABLE findings (
  run_id INTEGER NOT NULL REFERENCES research_runs(id),
  finding_id TEXT NOT NULL,
  family TEXT NOT NULL,
  tf TEXT NOT NULL,
  horizon INTEGER,
  description TEXT NOT NULL,
  n INTEGER NOT NULL,
  excess_mean_bps REAL,
  ci_lo REAL,
  ci_hi REAL,
  t REAL,
  p REAL,
  q_bh REAL,
  effect_size REAL,
  net_mean_bps REAL,
  details TEXT,
  PRIMARY KEY (run_id, finding_id)
);
CREATE INDEX idx_findings_q ON findings(q_bh)
