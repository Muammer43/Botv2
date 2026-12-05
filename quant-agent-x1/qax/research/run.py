"""Run the V0.3 market research on development data and record every test.

Every statistical test of a run is stored in research.db (`findings`), together with the split
lock id, so later phases can count how many hypotheses were looked at (needed for deflated
statistics in V0.6). Nothing here proposes or trades a strategy.
"""

from __future__ import annotations

import json
import time

from .. import __version__
from ..core.timeutil import iso
from ..database.connection import connect
from ..database.migrate import migrate
from . import analyses, stats
from .frame import build_frame


def run_research(view, research_db, tfs=("M15", "H1", "H4"), log=print) -> dict:
    con = connect(research_db)
    migrate(con, "research")
    t_start = time.monotonic()
    cur = con.execute("INSERT INTO research_runs(kind, phase, lock_id, code_version, params, started_at) VALUES (?,?,?,?,?,?)",
                      ("market_research_v03", view.phase, view.lock["lock_id"], __version__,
                       json.dumps({"tfs": list(tfs)}), int(time.time() * 1000)))
    run_id = cur.lastrowid
    con.commit()
    findings, desc, timing = [], {}, {}
    for tf in tfs:
        t0 = time.monotonic()
        fr = build_frame(view, tf)
        H = analyses.Horizon(fr)
        d = {"bars": len(fr), "first": iso(fr.ts[0]), "last": iso(fr.ts[-1]),
             "breaks": sum(fr.brk) - 1, "dropped_out_of_session": fr.dropped_out_of_session,
             "partial_buckets": fr.partial_buckets}
        f, d["unconditional"] = analyses.unconditional(H, tf); findings += f
        f, _ = analyses.past_return_buckets(H, tf, analyses.ewma_var(fr)); findings += f
        f, d["dependence"] = analyses.dependence(fr, tf); findings += f
        if tf in ("M15", "H1"):
            f, d["sessions"] = analyses.sessions(H, tf); findings += f
        f, d["regimes"] = analyses.regimes(H, tf); findings += f
        f, d["breakouts"] = analyses.breakouts(H, tf); findings += f
        desc[tf] = d
        timing[tf] = round(time.monotonic() - t0, 1)
        log(f"{tf}: {len(fr)} bars, {len(findings)} tests so far, {timing[tf]} s")
    q = stats.bh_fdr([f["p"] for f in findings])
    for f, qq in zip(findings, q):
        f["q_bh"] = qq
    con.executemany(
        "INSERT INTO findings VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
        [(run_id, f["id"], f["family"], f["tf"], f["horizon"], f["description"], f["n"], f.get("excess_mean_bps"),
          (f.get("excess_ci95") or [None, None])[0], (f.get("excess_ci95") or [None, None])[1], f["t"], f["p"], f["q_bh"],
          f.get("effect_size"), f.get("net_mean_bps"), json.dumps(f, default=str)) for f in findings])
    con.execute("UPDATE research_runs SET finished_at=?, status='ok', n_tests=?, data_from=?, data_to=? WHERE id=?",
                (int(time.time() * 1000), len(findings), view.start, view.end, run_id))
    con.commit()
    con.close()
    return {"run_id": run_id, "lock_id": view.lock["lock_id"], "phase": view.phase, "version": __version__,
            "n_tests": len(findings), "seconds": round(time.monotonic() - t_start, 1), "timing": timing,
            "describe": desc, "findings": findings}
