#!/usr/bin/env python3
"""Run a practical ES5.1 slice of Test262 against ./JScript.

The full Test262 corpus is ES2015+; this runner intentionally selects tests
with an `es5id`, skips Intl/module/async/unsupported-feature tests, injects the
Test262 harness, and reports reproducible pass/fail buckets.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_TEST262 = Path("/home/andrey/PROJECTS/Test262")
ENGINE = ROOT / "JScript"
TMP_DIR = ROOT / "tests" / ".test262_tmp"
SUPPORTED_FLAGS_SKIP = {"module", "async", "CanBlockIsFalse", "CanBlockIsTrue"}
KNOWN_ERRORS = {"Error", "EvalError", "RangeError", "ReferenceError",
                "SyntaxError", "TypeError", "URIError"}


def parse_meta(source: str) -> dict:
    m = re.search(r"/\*---(.*?)---\*/", source, re.S)
    meta: dict = {}
    if not m:
        return meta
    current = None
    for raw in m.group(1).splitlines():
        line = raw.rstrip()
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        stripped = line.strip()
        indent = len(line) - len(line.lstrip())
        if current == "negative" and indent > 0 and stripped.partition(":")[1]:
            key, _, value = stripped.partition(":")
            if not isinstance(meta.get("negative"), dict):
                meta["negative"] = {}
            meta["negative"][key.strip()] = value.strip()
            continue
        if stripped.startswith("- ") and current:
            if not isinstance(meta.get(current), list):
                meta[current] = []
            meta[current].append(stripped[2:].strip())
            continue
        key, sep, value = stripped.partition(":")
        if not sep:
            continue
        key, value = key.strip(), value.strip()
        if not value:
            current = key
            if key == "negative":
                meta[key] = {}
            else:
                meta[key] = []
            continue
        current = key
        if value.startswith("[") and value.endswith("]"):
            meta[key] = [x.strip() for x in value[1:-1].split(",") if x.strip()]
        else:
            meta[key] = value
    return meta


def inline_list(value) -> list[str]:
    if isinstance(value, list):
        return value
    if isinstance(value, str):
        return [value]
    return []


def choose_variants(meta: dict) -> list[str]:
    flags = set(inline_list(meta.get("flags", [])))
    if "module" in flags or "async" in flags:
        return []
    if "raw" in flags:
        return ["sloppy"]
    if "onlyStrict" in flags:
        return ["strict"]
    if "noStrict" in flags:
        return ["sloppy"]
    return ["sloppy", "strict"]


def load_harness(test262: Path, meta: dict) -> tuple[str, str | None]:
    files = ["sta.js", "assert.js"]
    for name in inline_list(meta.get("includes", [])):
        if name not in files:
            files.append(name)
    chunks = []
    for name in files:
        path = test262 / "harness" / name
        if not path.is_file():
            return "", f"missing harness/{name}"
        chunks.append(path.read_text(encoding="utf-8"))
    return "\n;\n".join(chunks), None


def make_script(test262: Path, source: str, meta: dict, variant: str) -> tuple[str | None, str | None]:
    harness, err = load_harness(test262, meta)
    if err:
        return None, err
    if "raw" in set(inline_list(meta.get("flags", []))):
        return source, None
    parts = []
    if variant == "strict":
        parts.append('"use strict";')
    parts.append(harness)
    parts.append(source)
    return "\n;\n".join(parts), None


def classify_result(meta: dict, returncode: int, output: str) -> tuple[bool, str]:
    if "negative" in meta:
        if returncode == 0:
            return False, "negative-expected-error"
        neg = meta.get("negative", {})
        expected_type = str(neg.get("type", "")) if isinstance(neg, dict) else ""
        # JScript reports parse failures as CompileError; Test262 calls them
        # SyntaxError, so accept either spelling for negative parse tests.
        type_ok = expected_type in output
        if expected_type == "SyntaxError" and "CompileError" in output:
            type_ok = True
        if expected_type and not type_ok:
            return False, f"negative-wrong-type:{expected_type}"
        return True, "pass-negative"
    if returncode != 0:
        first = output.strip().splitlines()[0] if output.strip() else f"exit {returncode}"
        if "Test262Error" in output:
            return False, "assertion"
        if "SyntaxError" in output or "CompileError" in output:
            return False, "parse/compile"
        if "Uncaught:" in output:
            return False, "runtime"
        return False, "process:" + first[:80]
    return True, "pass"


def run_one(test262: Path, test_path: Path, variant: str, timeout: float) -> dict:
    rel = str(test_path.relative_to(test262))
    try:
        source = test_path.read_text(encoding="utf-8")
        meta = parse_meta(source)
        script, err = make_script(test262, source, meta, variant)
        if err:
            return {"test": rel, "variant": variant, "ok": False, "bucket": err,
                    "output": ""}
        safe = re.sub(r"[^A-Za-z0-9_.-]+", "_", rel + "__" + variant)
        tmp = TMP_DIR / (safe + ".js")
        tmp.write_text(script, encoding="utf-8")
        try:
            proc = subprocess.run([str(ENGINE), str(tmp)], cwd=ROOT,
                                  stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                  text=True, timeout=timeout)
            output = proc.stdout or ""
            ok, bucket = classify_result(meta, proc.returncode, output)
        finally:
            try:
                tmp.unlink()
            except OSError:
                pass
        return {"test": rel, "variant": variant, "ok": ok, "bucket": bucket,
                "output": output[-1200:]}
    except subprocess.TimeoutExpired:
        return {"test": rel, "variant": variant, "ok": False, "bucket": "timeout",
                "output": ""}
    except Exception as e:  # harness/runner problem must be visible
        return {"test": rel, "variant": variant, "ok": False,
                "bucket": "runner-error", "output": repr(e)}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--test262", type=Path,
                    default=Path(os.environ.get("TEST262_DIR", DEFAULT_TEST262)))
    ap.add_argument("--timeout", type=float, default=40.0)
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 4) // 2))
    ap.add_argument("--limit", type=int, default=0, help="0 = all selected tests")
    ap.add_argument("--out", type=Path,
                    default=ROOT / "tests" / "test262" / "report.json")
    ap.add_argument("--fail-samples", type=int, default=30)
    args = ap.parse_args()

    test262 = args.test262.resolve()
    if not (test262 / "test").is_dir():
        print(f"Test262 not found: {test262}", file=sys.stderr)
        return 2
    if not ENGINE.is_file():
        print(f"Build JScript first: {ENGINE}", file=sys.stderr)
        return 2

    TMP_DIR.mkdir(parents=True, exist_ok=True)
    selected = []
    skipped = Counter()
    for path in sorted((test262 / "test").rglob("*.js")):
        if "intl402" in path.parts:
            skipped["intl"] += 1
            continue
        try:
            source = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            skipped["decode"] += 1
            continue
        meta = parse_meta(source)
        if not meta.get("es5id"):
            skipped["no-es5id"] += 1
            continue
        flags = set(inline_list(meta.get("flags", [])))
        if flags & SUPPORTED_FLAGS_SKIP:
            skipped["unsupported-flag"] += 1
            continue
        features = inline_list(meta.get("features", []))
        if features:
            skipped["features"] += 1
            continue
        variants = choose_variants(meta)
        if not variants:
            skipped["no-variant"] += 1
            continue
        selected.append((path, variants))
        if args.limit and len(selected) >= args.limit:
            break

    jobs = [(path, v) for path, variants in selected for v in variants]
    print(f"Test262: {test262}")
    print(f"selected files={len(selected)} runs={len(jobs)} skipped={dict(skipped)}")
    print(f"jobs={args.jobs} timeout={args.timeout}s")
    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
        futs = [ex.submit(run_one, test262, p, v, args.timeout) for p, v in jobs]
        for i, fut in enumerate(concurrent.futures.as_completed(futs), 1):
            results.append(fut.result())
            if i % 200 == 0 or i == len(futs):
                print(f"  {i}/{len(futs)}", flush=True)

    passed = [r for r in results if r["ok"]]
    failed = [r for r in results if not r["ok"]]
    buckets = Counter(r["bucket"] for r in failed)
    file_total = len({r["test"] for r in results})
    file_passed = len({r["test"] for r in passed})
    report = {
        "test262": str(test262),
        "selected_files": len(selected),
        "runs": len(results),
        "passed_runs": len(passed),
        "failed_runs": len(failed),
        "file_total": file_total,
        "file_passed": file_passed,
        "skipped": dict(skipped),
        "failure_buckets": dict(buckets),
        "fail_samples": failed[:args.fail_samples],
    }
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")

    print("\nSUMMARY")
    print(f"files passed: {file_passed}/{file_total}")
    print(f"runs passed:  {len(passed)}/{len(results)}")
    print("failure buckets:")
    for k, v in buckets.most_common():
        print(f"  {k}: {v}")
    print(f"report: {args.out}")
    if failed:
        print("\nFAIL SAMPLES")
        for r in failed[:args.fail_samples]:
            print(f"- {r['test']} [{r['variant']}] {r['bucket']}")
            first = (r["output"].strip().splitlines() or [""])[0]
            if first:
                print(f"    {first[:180]}")
    return 0 if not failed else 1


if __name__ == "__main__":
    raise SystemExit(main())
