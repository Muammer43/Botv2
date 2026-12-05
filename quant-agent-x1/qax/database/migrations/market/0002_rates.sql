CREATE TABLE rates (
  series TEXT NOT NULL,               -- e.g. 'DFF' (effective federal funds rate, percent p.a.)
  day TEXT NOT NULL,                  -- observation date YYYY-MM-DD
  value REAL NOT NULL,                -- percent per annum, as published
  source TEXT NOT NULL,
  ingest_run INTEGER NOT NULL,
  PRIMARY KEY (series, day)
) WITHOUT ROWID
