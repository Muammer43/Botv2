# CHANGELOG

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
