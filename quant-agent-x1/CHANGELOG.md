# CHANGELOG

## 0.5.0 — 2026-12-05 — V0.5 Strategy Discovery (+ FRED swap)

### Added
- Financing: `qax/data/providers/fred.py` (keyless FRED CSV, size-limited, strict validation, missing
  days skipped never filled), `market.db` migration 0002 `rates`, `qax/backtest/rates.py` (as-of
  previous-day lookup, stale -> error), `main.py sync-fred [--file]`. Cost model `swap_model`
  "rate_plus_markup" (default in config): long DFF + 2.5 %, short 1.5 % - DFF floored at 0; per-night
  rates in the engine; "fixed" and "none" kept.
- `qax/dsl/`: whitelisted, typed, causal expression language (no eval/exec; ~20 functions, 28
  variables incl. sessions and day/Asia levels), Strategy DNA with logic/content hashes and tamper
  check, DNA -> engine strategy via signal columns.
- `qax/discovery/`: research families A-L as 20 templates (I, K, L disabled with reasons), offline
  generator, budgeted loop on development data only with the in-sample gate screen, append-only
  trial ledger (`research.db` migration 0002, SQL triggers), failed-idea archive, Turkish report.
- `main.py discover`, `main.py ledger`; `[gates]` and `[discovery]` config sections; 111 new tests (53 of them parametrised DSL attack/invalid-input cases) in
  `tests/v05/` (15/15 mutations caught after 3 tests were added); results in `reports/v0.5/`.

### Changed
- Reference backtests re-run with FRED swap (`reports/v0.5/backtest_ref_fred/`; V0.4 reports kept).
- SVG ticks no longer print "-0".

### Result
- Buy-and-hold H4 2010-2020: -26.0 % (fixed 5.5 %) -> +3.7 % (FRED), spot +42.6 %.
- Discovery: 163 new trials (20 ideas) + 3 retroactive V0.4 trials; **0 pass the development screen**;
  median expectancy -0.062R (random-entry median -0.059R). No strategy candidate.

## 0.4.0 — 2026-12-05 — V0.4 Backtest Core

### Added
- `qax/backtest/`: bid/ask price series, causal features, cost model (real spread with stress
  multiplier, commission, slippage, swap with Wednesday triple, broker stop-out), event-driven
  single-position engine (next-open fills, gap/stop/target rules, time exits, end-of-data close),
  risk guard (risk per trade, daily/weekly limits, 15 % hard-drawdown halt, 2x leverage, minimum
  unit), look-ahead-proof strategy `Context`, snapshot/restore, metrics, deterministic result hash.
- Reference strategies: buy-and-hold benchmark, random entry null model, pivot breakout.
- `main.py backtest-ref`; `[costs]` and `[backtest]` config sections; 23 new tests in `tests/v04/`
  (all ARCHITECTURE §7 mandatory tests, 7/7 mutations caught); results in `reports/v0.4/`.

### Result
- Random entry: 20/20 seeds lose (median -0.062R per trade). Pivot breakout H4: PF 1.11 at 1x cost,
  negative at 2x - far below the robustness gate. Nothing here is a strategy candidate.

## 0.3.0 — 2026-12-05 — V0.3 Quantitative Market Research

### Added
- `qax/research/`: statistics core (Newey-West HAC, block bootstrap, robust ACF, Ljung-Box,
  Lo-MacKinlay variance ratio, Benjamini-Hochberg), development-only research frame, analyses
  (unconditional distributions, sigma-normalised past-return buckets, dependence, sessions with
  US/UK DST, day of week, efficiency-ratio regimes with random-walk thresholds and an "uncertain"
  class, volatility regimes, confirmed-pivot breakouts), research.db finding registry, Turkish
  Markdown report and dependency-free SVG charts.
- `qax/indicators/` (promoted V0.1 indicator and pivot prototypes).
- `main.py research`; 17 new tests in `tests/v03/`; results in `reports/v0.3/`.

### Result
- 221 tests on development data: no direction edge that survives spread; volatility clustering strong.
  One weak hypothesis candidate (H4 upside pivot breakout, 5 bars; q = 0.17). No strategy proposed.

## 0.2.0 — 2026-12-05 — V0.2 Data Intelligence Foundation

### Added
- `qax/` package: config (10,000 USD paper capital), secrets/.env, redacting logs, SQLite WAL
  connection, checksummed forward-only migrations, verified backup/restore.
- Market data layer: Bar model, validation (reject/flag, never repair), DST-aware historical XAU
  calendar (era 1/2, closures, Good Friday, US holidays), idempotent MarketStore with conflict log
  and outlier flags, M15 → H1/H4 resampling without look-ahead, bar finality clock.
- Providers: EV Trading Labs archive reader (zip in place, traversal/symlink/size checks),
  Twelve Data stdlib client (rate limit, retry/backoff, backward paging, forming-bar filter,
  key never logged), CSV import.
- Hourly spread model for mid-only live data; quality report; Twelve Data vs EV cross-check;
  write-once data split lock with fingerprints and phase-limited `DataView`, audited final-test access.
- `main.py` CLI, `scripts/install_termux.sh` (manual), `tools/data_audit/compare_derived_h1.py`.
- 46 new tests in `tests/v02/`; real-data results in `reports/v0.2/`.
- `config/data_split.lock.json` (lock id 58312e73fdac3488).

### Fixed
- Log redaction left the token of `Authorization: Bearer <token>` visible (found by a new test).
- Calendar treated the Thursday-evening session before Good Friday as open (found by the real-data quality report).

## 0.1.1 — 2026-12-05 — Historical data intake (pre-V0.2)

### Added
- Quality audit of the user-supplied EV Trading Labs XAUUSD archive (M15/H1, 2010-01-01 → 2026-12-01,
  bid + ask): `tools/data_audit/evtradelabs_audit.py`, results in `reports/v0.2-pre/`.
- Cross-check against Twelve Data: `tools/data_audit/compare_twelvedata.py`.
- `reports/v0.2-pre/DATA_INTAKE_REPORT.md` (quality, regime summary, split proposal, source decision).

### Changed
- Data source decision: history = EV Trading Labs, recent/live = Twelve Data (ARCHITECTURE §3a, §8; ROADMAP V0.2).
- Attribution for EV Trading Labs added to THIRD_PARTY_NOTICES and LICENSE_REVIEW.

## 0.1.0 — 2026-12-05 — V0.1 Source Code Intelligence

### Added
- Source audit of 6 uploaded archives (Vibe-Trading archive was not uploaded): `docs/SOURCE_AUDIT.md`.
- File/function-level reuse plan: `docs/SOURCE_MAP.md`; `THIRD_PARTY_NOTICES.md`.
- `docs/DEPENDENCY_MATRIX.md`, `docs/LICENSE_REVIEW.md`, `docs/ARCHITECTURE.md`,
  `docs/DEVELOPMENT_ROADMAP.md`, `docs/TERMUX_COMPATIBILITY.md`.
- Executable source-audit evidence: `tools/source_audit/atsa_findings.py`.
- Prototypes (standard library only): reference indicators SMA/EMA/RSI/ATR with streaming API
  (`prototypes/qax_proto/indicators.py`), confirmed swing pivots (`prototypes/qax_proto/pivots.py`).
- Tests: TA-Lib parity, streaming == batch, prefix invariance, pivot confirmation delay,
  SQLite WAL concurrency, IANA time zones / DST, Starlette health endpoint.
- Probes: `scripts/termux_compat_check.py` (device probe), `scripts/twelvedata_probe.py`.
- Real test and probe outputs under `reports/v0.1/`.

### Not included (by design)
- No trading bot, strategy, backtest engine, dashboard or paper trading yet.
