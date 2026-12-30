#!/usr/bin/env python3
"""Retry only residual timeout entries in results.jsonl with live logging.

Features:
- перезапускает только записи с bucket == "timeout";
- сразу пишет в лог и stdout старт/финиш каждого теста (без ожидания порядка);
- каждый тест выполняется в отдельной process-group и убивается целиком по таймауту;
- журнал результатов пишется инкрементально (`timeout_retry_journal.jsonl`), чтобы
  прерванный запуск не терял уже полученные данные.
"""
import argparse
import csv
import datetime as dt
import json
import signal
import sys
import threading
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import run_test262_compare as cmp  # noqa: E402

RUN = ROOT / "tmp/test262_compare/full_run_20260505"

_log_lock = threading.Lock()
_journal_lock = threading.Lock()


def log_line(log_path, text):
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%H:%M:%S")
    line = f"[{stamp}] {text}"
    with _log_lock:
        print(line, flush=True)
        if log_path is not None:
            with log_path.open("a", encoding="utf-8") as f:
                f.write(line + "\n")
                f.flush()


def append_journal(journal_path, rec):
    with _journal_lock:
        with journal_path.open("a", encoding="utf-8") as f:
            f.write(json.dumps(rec, ensure_ascii=False) + "\n")
            f.flush()


def preserve_output_paths(engine_name):
    p = RUN / engine_name / engine_name / "results.jsonl"
    return p


def retry_engine(engine_name, test262, timeout, retry_mult, workers):
    results_path = preserve_output_paths(engine_name)
    eng_dir = results_path.parent
    log_path = eng_dir / "timeout_retry.log"
    journal_path = eng_dir / "timeout_retry_journal.jsonl"
    rows = [json.loads(l) for l in results_path.open(encoding="utf-8") if l.strip()]
    to_retry = [r for r in rows if r.get("bucket") == "timeout"]
    if not to_retry:
        log_line(log_path, f"[{engine_name}] no timeout entries")
        return
    # Merge any previous journal entries first (supports resume after kill).
    journal = {}
    if journal_path.exists():
        for line in journal_path.open(encoding="utf-8"):
            line = line.strip()
            if line:
                rec = json.loads(line)
                journal[(rec["test"], rec["variant"])] = rec
    log_line(log_path, f"[{engine_name}] retrying {len(to_retry)} timeout runs "
                       f"(timeout={timeout}, retry_mult={retry_mult}, workers={workers}, "
                       f"journal_entries={len(journal)})")
    engine = cmp.ADAPTERS[engine_name]

    stop = threading.Event()
    active = set()
    active_lock = threading.Lock()

    def do_one(r):
        key = (r["test"], r["variant"])
        tp = test262 / r["test"]
        source = cmp.read_raw_text(tp)
        meta = cmp.parse_metadata(source)
        log_line(log_path, f"[{engine_name}] START {r['test']} ({r['variant']})")
        t0 = dt.datetime.now()
        rec = cmp.run_one(engine, test262, tp, meta, r["test"], r["variant"], timeout, retry_mult)
        dur = int((dt.datetime.now() - t0).total_seconds() * 1000)
        log_line(log_path, f"[{engine_name}] DONE  {r['test']} ({r['variant']}) -> "
                           f"{rec['status']}/{rec['bucket']} in {dur}ms")
        append_journal(journal_path, rec)
        return key, rec

    def handle_sig(signum, frame):
        log_line(log_path, f"[{engine_name}] signal {signum}: stopping (finished entries are in journal)")
        stop.set()
        cmp.terminate_active_children()
        raise KeyboardInterrupt

    old_term = signal.signal(signal.SIGTERM, handle_sig)
    old_int = signal.signal(signal.SIGINT, handle_sig)
    pending = [r for r in to_retry if (r["test"], r["variant"]) not in journal]
    log_line(log_path, f"[{engine_name}] pending after journal merge: {len(pending)}")
    ex = ThreadPoolExecutor(max_workers=max(1, workers))
    try:
        futs = [ex.submit(do_one, r) for r in pending]
        for fut in as_completed(futs):
            key, rec = fut.result()
            journal[key] = rec
        ex.shutdown(wait=True)
    except KeyboardInterrupt:
        cmp.terminate_active_children()
        ex.shutdown(wait=False, cancel_futures=True)
        log_line(log_path, f"[{engine_name}] interrupted; journal saved ({len(journal)} entries)")
    finally:
        signal.signal(signal.SIGTERM, old_term)
        signal.signal(signal.SIGINT, old_int)

    out = [journal.get((r["test"], r["variant"]), r) for r in rows]
    with results_path.open("w", encoding="utf-8") as f:
        for r in out:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    summary = cmp.summarize(out).get(engine_name, {})
    (eng_dir / "summary.json").write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    failures = [r for r in out if r.get("status") != "passed"]
    with (eng_dir / "failures.csv").open("w", newline="", encoding="utf-8") as ff:
        w = csv.DictWriter(ff, fieldnames=["engine","test","variant","edition","edition_detail","bucket","category","exit_code","duration_ms","first_line"])
        w.writeheader()
        for r in failures:
            w.writerow({k: r.get(k, "") for k in w.fieldnames})
    with (eng_dir / "run.log").open("a", encoding="utf-8") as logf:
        logf.write(f"timeout_retry_patch2_utc={dt.datetime.now(dt.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')} "
                   f"retried={len(to_retry)} timeout={timeout} retry_mult={retry_mult} workers={workers}\n")
    still = sum(1 for r in out if r.get("bucket") == "timeout")
    log_line(log_path, f"[{engine_name}] DONE passed={summary.get('passed')} failed={summary.get('failed')} "
                       f"residual_timeouts={still}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--engines", default="duktape,besen")
    ap.add_argument("--test262", type=Path, default=cmp.DEFAULT_TEST262)
    ap.add_argument("--timeout", type=float, default=100.0)
    ap.add_argument("--retry-mult", type=float, default=1.0)
    ap.add_argument("--workers", type=int, default=8)
    args = ap.parse_args()
    for e in [x.strip() for x in args.engines.split(",") if x.strip()]:
        retry_engine(e, args.test262.resolve(), args.timeout, args.retry_mult, args.workers)


if __name__ == "__main__":
    main()
