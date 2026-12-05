#!/usr/bin/env python3
"""QUANT AGENT X1 - command line (V0.4: data layer, market research, backtest core; no live/paper loop or web terminal yet).

    python3 main.py init-db
    python3 main.py import-evtl <zip-or-folder> [--end 2026-12-02]
    python3 main.py sync-td [--tf M15]
    python3 main.py crosscheck-td --from 2026-11-24 --to 2026-12-02
    python3 main.py fit-spread [--to 2026-12-02]
    python3 main.py quality-report [--out reports/v0.2]
    python3 main.py split-lock | split-verify
    python3 main.py backup | restore <backup-dir>
    python3 main.py status
    python3 main.py research [--out reports/v0.3]   # development data only
    python3 main.py backtest-ref [--out reports/v0.4]   # reference backtests, development data only
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from pathlib import Path

from qax import __version__
from qax.core.config import ROOT, load_config
from qax.core.logging import setup_logging
from qax.core.secrets import env_file_permissions_ok, load_env_file
from qax.core.timeutil import iso, now_ms, parse_utc, tf_ms

LOCK_PATH = ROOT / "config" / "data_split.lock.json"


def _store(cfg):
    from qax.data.store import MarketStore
    cfg.data_dir.mkdir(parents=True, exist_ok=True)
    return MarketStore(cfg.db_path("market"))


def _print(obj) -> None:
    print(json.dumps(obj, indent=1, ensure_ascii=False, sort_keys=True, default=str))


def cmd_init_db(cfg, a):
    from qax.database.migrate import current_version
    s = _store(cfg)
    _print({"market_db": str(cfg.db_path("market")), "schema_version": current_version(s.con)})


def cmd_import_evtl(cfg, a):
    from qax.data.providers.evtradelabs import EVTradeLabsArchive
    arc = EVTradeLabsArchive(a.path)
    s = _store(cfg)
    t0 = time.monotonic()
    end = parse_utc(a.end)
    stats = s.ingest(arc.bars(cfg["market.symbol"], a.tf, end_ms=end), "evtradelabs",
                     {"archive": Path(a.path).name, "fingerprint": arc.fingerprint(), "tf": a.tf, "end": a.end,
                      "license": arc.license}, reject_closed_market=False, outlier_z=float(cfg["data.outlier_robust_z"]))
    stats["seconds"] = round(time.monotonic() - t0, 1)
    stats["license"] = arc.license
    _print(stats)


def _td_client(cfg, store):
    from qax.data.providers.twelvedata import TwelveDataClient
    return TwelveDataClient.from_config(cfg, fetch_logger=store.log_fetch)


def cmd_sync_td(cfg, a):
    from qax.data.sync import sync_live
    s = _store(cfg)
    _print(sync_live(s, _td_client(cfg, s), cfg, tf=a.tf))


def cmd_crosscheck_td(cfg, a):
    from qax.data import crosscheck
    s = _store(cfg)
    start, end = parse_utc(a.from_), parse_utc(a.to)
    sym = cfg["market.symbol"]
    ref = {b.ts: b.mid() for b in s.bars(sym, a.tf, start, end) if b.source == "evtradelabs"}
    from qax.data.validate import validate
    other = {}
    rejected = 0
    for b in _td_client(cfg, s).fetch_bars(a.tf, start, end, symbol=sym):
        rej, _ = validate(b, reject_closed_market=True)
        if rej:
            rejected += 1
        else:
            other[b.ts] = b.mid()
    res = crosscheck.compare(ref, other)
    res["twelvedata_rejected_closed_market_or_invalid"] = rejected
    crosscheck.record(s.con, "evtradelabs", "twelvedata", a.tf, start, end, res)
    _print(res)


def cmd_fit_spread(cfg, a):
    from qax.data import spread_model
    s = _store(cfg)
    sym = cfg["market.symbol"]
    to = parse_utc(a.to)
    days = int(cfg["spread_model.lookback_days"])
    start = to - days * 86_400_000
    # fit on the first (lookback - 30) days, evaluate out-of-sample on the last 30 days, then refit on all
    split = to - 30 * 86_400_000
    q = (float(cfg["spread_model.quantile_normal"]), float(cfg["spread_model.quantile_conservative"]))
    m_is = spread_model.fit(s.bars(sym, "M15", start, split), *q)
    oos = spread_model.evaluate(m_is, s.bars(sym, "M15", split, to))
    model = spread_model.fit(s.bars(sym, "M15", start, to), *q)
    spread_model.save(s.con, model, sym)
    _print({"model_id": model["model_id"], "from": iso(model["data_from"]), "to": iso(model["data_to"]),
            "oos_last_30d_with_model_fitted_before": oos,
            "hours": {h: v for h, v in sorted(model["hours"].items())}})


def cmd_quality(cfg, a):
    from qax.data import quality
    s = _store(cfg)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    t0 = time.monotonic()
    rep = quality.build(s, cfg["market.symbol"], a.tf)
    rep["seconds"] = round(time.monotonic() - t0, 1)
    quality.write(rep, out / f"data_quality_{a.tf}.json", out / f"DATA_QUALITY_{a.tf}.md")
    _print({k: rep[k] for k in ("first", "last", "bars", "sources", "flags", "gaps", "unexpected_missing_bars", "seconds")})


def cmd_split_lock(cfg, a):
    from qax.data import split
    s = _store(cfg)
    lock = split.compute_lock(s.con, cfg["market.symbol"], "M15")
    status = split.write_lock(LOCK_PATH, lock)
    _print({"status": status, "path": str(LOCK_PATH), **lock})


def cmd_split_verify(cfg, a):
    from qax.data import split
    _print(split.verify_lock(_store(cfg).con, LOCK_PATH))


def cmd_backup(cfg, a):
    from qax.database.backup import backup
    dbs = [p for p in (cfg.db_path(n) for n in ("market", "trading", "research")) if p.exists()]
    dest = backup(dbs, cfg.data_dir / "backups")
    _print({"backup_dir": str(dest), "manifest": json.loads((dest / "manifest.json").read_text())})


def cmd_restore(cfg, a):
    from qax.database.backup import restore
    if not a.yes:
        print("Geri yükleme mevcut veritabanlarını değiştirir. Onay için --yes ekleyin.", file=sys.stderr)
        return 2
    _print(restore(Path(a.backup_dir), cfg.data_dir))


def cmd_research(cfg, a):
    from qax.data import split
    from qax.research import report
    from qax.research.run import run_research
    s = _store(cfg)
    v = split.verify_lock(s.con, LOCK_PATH)
    if not v["ok"]:
        print(f"Split kilidi doğrulanamadı: {v}", file=sys.stderr)
        return 1
    lock = json.loads(LOCK_PATH.read_text())
    view = split.DataView(s, lock, "development")
    res = run_research(view, cfg.db_path("research"), log=lambda m: print(m, file=sys.stderr))
    summ = report.write(res, Path(a.out))
    _print({k: res[k] for k in ("run_id", "lock_id", "phase", "n_tests", "seconds", "timing")} | summ)


def cmd_backtest_ref(cfg, a):
    from qax.backtest.run import run_reference, write_markdown
    from qax.data import split
    s = _store(cfg)
    if not split.verify_lock(s.con, LOCK_PATH)["ok"]:
        print("Split kilidi doğrulanamadı.", file=sys.stderr)
        return 1
    view = split.DataView(s, json.loads(LOCK_PATH.read_text()), "development")
    t0 = time.monotonic()
    res = run_reference(view, cfg, Path(a.out), random_seeds=a.seeds, log=lambda m: print(m, file=sys.stderr))
    write_markdown(res, Path(a.out) / "BACKTEST_REFERENCE_DEV.md")
    _print({"runs": len(res["runs"]), "seconds": round(time.monotonic() - t0, 1), "timing": res["timing"]})


def cmd_status(cfg, a):
    from qax.data.sync import freshness
    s = _store(cfg)
    sym = cfg["market.symbol"]
    out = {"version": __version__, "now_utc": iso(now_ms()), "capital_usd": cfg["account.initial_capital_usd"],
           "bars": {src: s.count(sym, "M15", src) for src in ("evtradelabs", "twelvedata")},
           "freshness": freshness(s, sym, "M15", now_ms(), cfg), "split_lock": LOCK_PATH.exists()}
    _print(out)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="qax", description=f"QUANT AGENT X1 {__version__}")
    ap.add_argument("--config", help="extra TOML file overlaid on config/default.toml")
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("init-db")
    p = sub.add_parser("import-evtl"); p.add_argument("path"); p.add_argument("--tf", default="M15"); p.add_argument("--end", default="2026-12-02")
    p = sub.add_parser("sync-td"); p.add_argument("--tf", default="M15")
    p = sub.add_parser("crosscheck-td"); p.add_argument("--from", dest="from_", required=True); p.add_argument("--to", required=True); p.add_argument("--tf", default="M15")
    p = sub.add_parser("fit-spread"); p.add_argument("--to", default="2026-12-02")
    p = sub.add_parser("quality-report"); p.add_argument("--out", default="reports/v0.2"); p.add_argument("--tf", default="M15")
    sub.add_parser("split-lock"); sub.add_parser("split-verify"); sub.add_parser("backup")
    p = sub.add_parser("restore"); p.add_argument("backup_dir"); p.add_argument("--yes", action="store_true")
    sub.add_parser("status")
    p = sub.add_parser("research"); p.add_argument("--out", default="reports/v0.3")
    p = sub.add_parser("backtest-ref"); p.add_argument("--out", default="reports/v0.4"); p.add_argument("--seeds", type=int, default=20)
    a = ap.parse_args(argv)
    env = ROOT / ".env"
    load_env_file(env)
    if not env_file_permissions_ok(env):
        print("UYARI: .env dosyası grup/diğer kullanıcılar tarafından okunabilir (chmod 600 önerilir).", file=sys.stderr)
    cfg = load_config(a.config)
    setup_logging(cfg.data_dir / "logs")
    return globals()["cmd_" + a.cmd.replace("-", "_").replace("quality_report", "quality")](cfg, a) or 0


if __name__ == "__main__":
    sys.exit(main())
