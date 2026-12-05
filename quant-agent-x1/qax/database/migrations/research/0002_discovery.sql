CREATE TABLE discovery_runs (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  started_at INTEGER NOT NULL,
  finished_at INTEGER,
  version TEXT NOT NULL,
  mode TEXT NOT NULL,
  seed INTEGER NOT NULL,
  budget TEXT NOT NULL,
  phase TEXT NOT NULL CHECK (phase = 'development'),
  lock_id TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'running',
  summary TEXT
);
CREATE TABLE hypotheses (
  template TEXT PRIMARY KEY,           -- one research idea; its parameter variants are NOT independent
  family TEXT NOT NULL,
  title TEXT NOT NULL,
  hypothesis TEXT NOT NULL,
  rationale TEXT NOT NULL,
  source TEXT NOT NULL,
  created_at INTEGER NOT NULL
);
CREATE TABLE strategies (
  strategy_id TEXT PRIMARY KEY,
  logic_hash TEXT NOT NULL UNIQUE,
  content_hash TEXT NOT NULL,
  template TEXT NOT NULL REFERENCES hypotheses(template),
  family TEXT NOT NULL,
  dna TEXT NOT NULL,
  validation_status TEXT NOT NULL DEFAULT 'candidate',
  created_at INTEGER NOT NULL,
  first_run INTEGER
);
CREATE TABLE trial_ledger (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  run_id INTEGER,                      -- NULL for trials recorded retroactively (before V0.5)
  strategy_id TEXT NOT NULL,
  template TEXT NOT NULL,
  family TEXT NOT NULL,
  phase TEXT NOT NULL,
  lock_id TEXT NOT NULL,
  registered_at INTEGER NOT NULL,
  note TEXT
);
CREATE TABLE trial_results (
  trial_id INTEGER PRIMARY KEY REFERENCES trial_ledger(id),
  finished_at INTEGER NOT NULL,
  status TEXT NOT NULL CHECK (status IN ('ok','error')),
  metrics TEXT,
  screen TEXT,
  passed_screen INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE failed_ideas (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  run_id INTEGER,
  strategy_id TEXT,
  template TEXT NOT NULL,
  stage TEXT NOT NULL CHECK (stage IN ('dsl','duplicate','budget','backtest','screen','disabled')),
  reason TEXT NOT NULL,
  detail TEXT,
  created_at INTEGER NOT NULL
);
CREATE TRIGGER trial_ledger_no_update BEFORE UPDATE ON trial_ledger BEGIN SELECT RAISE(ABORT, 'trial_ledger is append-only'); END;
CREATE TRIGGER trial_ledger_no_delete BEFORE DELETE ON trial_ledger BEGIN SELECT RAISE(ABORT, 'trial_ledger is append-only'); END;
CREATE TRIGGER trial_results_no_update BEFORE UPDATE ON trial_results BEGIN SELECT RAISE(ABORT, 'trial_results is append-only'); END;
CREATE TRIGGER trial_results_no_delete BEFORE DELETE ON trial_results BEGIN SELECT RAISE(ABORT, 'trial_results is append-only'); END;
CREATE TRIGGER failed_ideas_no_delete BEFORE DELETE ON failed_ideas BEGIN SELECT RAISE(ABORT, 'failed_ideas is append-only'); END;
CREATE INDEX trial_ledger_template ON trial_ledger(template)
