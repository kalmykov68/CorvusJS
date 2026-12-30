#!/usr/bin/env python3
"""Repair results.jsonl entries whose temp filename slug collided (old slug[:120])."""
import argparse
import csv
import json
import sys
import datetime as dt
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import run_test262_compare as cmp  # noqa: E402


def old_slug(s: str) -> str:
    import re
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", s).strip("_")[:120]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("results", type=Path)
    ap.add_argument("--test262", type=Path, default=cmp.DEFAULT_TEST262)
    ap.add_argument("--timeout", type=float, default=10.0)
    ap.add_argument("--retry-mult", type=float, default=4.0)
    ap.add_argument("--workers", type=int, default=8)
    args = ap.parse_args()

    results_path = args.results
    eng_dir = results_path.parent
    engine_name = eng_dir.name
    engine = cmp.ADAPTERS[engine_name]
    test262 = args.test262.resolve()

    rows = [json.loads(l) for l in results_path.open(encoding="utf-8") if l.strip()]
    groups = defaultdict(list)
    for r in rows:
        key = (r["test"], r["variant"])
        base = old_slug(f"{engine_name}__{r['test']}__{r['variant']}")
        groups[base].append(key)
    colliding = sorted({k for v in groups.values() if len(v) > 1 for k in v})
    print(f"colliding keys: {len(colliding)}")

    def do_one(key):
        rel, variant = key
        tp = test262 / rel
        source = cmp.read_raw_text(tp)
        meta = cmp.parse_metadata(source)
        return cmp.run_one(engine, test262, tp, meta, rel, variant, args.timeout, args.retry_mult)

    new_by_key = {}
    with ThreadPoolExecutor(max_workers=max(1, args.workers)) as ex:
        for rec in ex.map(do_one, colliding):
            new_by_key[(rec["test"], rec["variant"])] = rec
            if len(new_by_key) % 500 == 0:
                print(f"rerun {len(new_by_key)}/{len(colliding)}", flush=True)

    out_rows = []
    for r in rows:
        out_rows.append(new_by_key.get((r["test"], r["variant"]), r))

    with results_path.open("w", encoding="utf-8") as f:
        for r in out_rows:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")

    summary = cmp.summarize(out_rows).get(engine_name, {})
    (eng_dir / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    failures = [r for r in out_rows if r.get("status") != "passed"]
    with (eng_dir / "failures.csv").open("w", newline="", encoding="utf-8") as ff:
        w = csv.DictWriter(ff, fieldnames=["engine","test","variant","edition","edition_detail","bucket","category","exit_code","duration_ms","first_line"])
        w.writeheader()
        for r in failures:
            w.writerow({k: r.get(k, "") for k in w.fieldnames})
    with (eng_dir / "run.log").open("a", encoding="utf-8") as logf:
        logf.write(f"collision_repair_utc={dt.datetime.now(dt.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')} repaired={len(colliding)} workers={args.workers}\n")
    print("repaired", len(colliding), "passed=", summary.get("passed"), "failed=", summary.get("failed"))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
