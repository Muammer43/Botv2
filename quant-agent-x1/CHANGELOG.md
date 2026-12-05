# CHANGELOG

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
