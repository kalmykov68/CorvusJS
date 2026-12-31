#!/usr/bin/env python3
"""Run the full Test262 corpus with the explicit CorvusJS `$262` harness.

Unlike the curated `run_es5.py`/`run_es2015.py` regression slices, this runner
walks every `test/**/*.js` file, parses Test262 YAML metadata, executes every
runnable variant (sloppy + strict, or the single module-goal run), and writes
reproducible artifacts required by AGENTS.md:

  report-full.json      summary + buckets + samples (at completion)
  results-full.jsonl    one JSON record per run/file (path, run, status,
                        error_type, error_message), written incrementally
  excluded-full.csv     path, reason, category (after metadata scan)
  failures-full.csv     path, run, error_type, error_message, repro_hint,
                        written incrementally
  run-full.log          Test262 commit, FPC/OS/command, jobs, start/end, totals

Harness files live in `tests/test262/harness/`:
  262.js             -- print wrapper, $262.global/evalScript/detachArrayBuffer/gc
  doneprintHandle.js -- $DONE for async tests
Unavailable host primitives (agent/AbstractModuleSource)
are not stubbed; tests needing them are excluded as `host-required`.

Module-goal tests (`flags: [module]`) are executed through the CLI
`--test262-harness-module` mode: the Test262 harness is evaluated as a classic
script in the same realm, then the test file is evaluated as an ES module via
the local file loader (relative imports and `_FIXTURE.js`/JSON fixtures resolve
from the test directory). Non-module tests run via `--test262-harness` with
the original Test262 path as optional referrer, so dynamic `import()` also uses
the local file loader and resolves relative fixtures from the test directory
even though the test source is copied to a temporary file for strict-prefix
injection.
"""
from __future__ import annotations

import argparse
import atexit
import concurrent.futures
import csv
import datetime as dt
import json
import os
import platform
import re
import subprocess
import sys
from collections import Counter, defaultdict
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from run_es5 import (  # noqa: E402
    ENGINE,
    ROOT,
    TMP_DIR,
    classify_result,
    parse_meta as parse_meta_basic,
)

try:
    import yaml  # type: ignore
except Exception:  # pragma: no cover - fallback keeps the runner stdlib-only
    yaml = None

DEFAULT_TEST262 = Path("/home/andrey/PROJECTS/Test262")
HARNESS_DIR = Path(__file__).resolve().parent / "harness"
HARNESS_262 = HARNESS_DIR / "262.js"
HARNESS_DONE = HARNESS_DIR / "doneprintHandle.js"
ARTIFACTS_DIR = Path(__file__).resolve().parent / "artifacts"

# Features CorvusJS implements and that the full runner is allowed to exercise.
# Everything else is explicitly classified as `feature-not-implemented` (or
# `host-required` / `harness-limitation` for special cases).
SUPPORTED_FEATURES = {
    # ES2015-ES2020 core syntax/objects.
    "let", "const", "arrow-function", "class", "computed-property-names",
    "destructuring-binding", "destructuring-assignment", "default-parameters",
    "rest-parameters", "object-rest", "object-spread", "template", "super",
    "new.target", "for-of", "exponentiation", "Symbol", "Symbol.iterator",
    "Symbol.toPrimitive", "Symbol.toStringTag", "Symbol.hasInstance",
    "Symbol.match", "Symbol.replace", "Symbol.search", "Symbol.split",
    "Symbol.isConcatSpreadable", "Symbol.prototype.description",
    "Symbol.species", "Symbol.asyncIterator", "Symbol.matchAll",
    "Symbol.unscopables", "symbols-as-weakmap-keys",
    "Map", "Set", "WeakMap", "WeakSet", "Reflect", "Reflect.construct",
    "Reflect.set", "Reflect.setPrototypeOf", "Promise",
    "Promise.allSettled", "Promise.any", "Promise.prototype.finally",
    "promise-try", "promise-with-resolvers", "AggregateError", "error-cause",
    "Error.isError", "Object.is", "Object.fromEntries", "Object.hasOwn",
    "__proto__", "globalThis", "optional-chaining", "coalesce-expression",
    "logical-assignment-operators", "optional-catch-binding",
    "numeric-separator-literal", "hashbang", "for-in-order", "json-superset",
    "well-formed-json-stringify", "u180e", "string-trimming",
    "String.fromCodePoint", "String.prototype.at", "String.prototype.endsWith",
    "String.prototype.includes", "String.prototype.isWellFormed",
    "String.prototype.matchAll", "String.prototype.replaceAll",
    "String.prototype.toWellFormed", "String.prototype.trimEnd",
    "String.prototype.trimStart", "Array.prototype.at",
    "Array.prototype.flat", "Array.prototype.flatMap",
    "Array.prototype.includes", "Array.prototype.values",
    "Array.fromAsync", "array-grouping", "array-find-from-last",
    "change-array-by-copy", "stable-array-sort", "Math.sumPrecise",
    # Classes/private/static/resource management.
    "class-fields-public", "class-fields-private", "class-fields-private-in",
    "class-methods-private", "class-static-methods-private",
    "class-static-fields-public", "class-static-fields-private",
    "class-static-block", "explicit-resource-management",
    "nonextensible-applies-to-private",
    # Generators/async/iterators.
    "generators", "async-functions", "async-iteration", "iterator-helpers",
    # Typed arrays / binary / shared memory.
    "BigInt", "TypedArray", "TypedArray.prototype.at", "DataView",
    "ArrayBuffer", "SharedArrayBuffer", "Atomics", "Atomics.waitAsync",
    "Float16Array", "Float32Array", "Float64Array", "Int8Array", "Int16Array",
    "Int32Array", "Uint8Array", "Uint16Array", "Uint32Array",
    "Uint8ClampedArray", "DataView.prototype.getFloat32",
    "DataView.prototype.getFloat64", "DataView.prototype.getInt16",
    "DataView.prototype.getInt32", "DataView.prototype.getInt8",
    "DataView.prototype.getUint16", "DataView.prototype.getUint32",
    "DataView.prototype.setUint8", "resizable-arraybuffer",
    "arraybuffer-transfer", "uint8array-base64",
    "align-detached-buffer-semantics-with-web-reality",
    # Proxy/weak/regexp.
    "Proxy", "proxy-missing-checks", "WeakRef", "FinalizationRegistry",
    "regexp-dotall", "regexp-match-indices", "regexp-v-flag",
    "regexp-named-groups", "regexp-lookbehind", "regexp-duplicate-named-groups",
    "regexp-unicode-property-escapes", "regexp-modifiers", "RegExp.escape",
    # ES2015 modules / dynamic import / import attributes / JSON modules / TLA.
    "dynamic-import", "import.meta", "import-attributes", "json-modules",
    "arbitrary-module-namespace-names", "export-star-as-namespace-from-module",
    "top-level-await",
    # Small ES2019-ES2026 library features and harness hooks.
    "set-methods", "upsert", "stable-typedarray-sort",
    "tail-call-optimization", "host-gc-required", "IsHTMLDDA",
    "cross-realm",
}

# `module` is a Test262 goal flag handled by selected_variants/run_one via
# `--test262-harness-module`; it is not an error like unsupported agent flags.
SUPPORTED_FLAGS = {
    "onlyStrict", "noStrict", "raw", "async", "generated", "non-deterministic",
    "module",
}

HOST_FEATURES = {
}

# Fixed status categories expected in the summary (AGENTS.md).
STATUS_CATEGORY_ORDER = [
    "host-required", "harness-limitation", "feature-not-implemented",
    "known-failure", "fixture", "parse-error", "timeout", "crash",
]


def meta_list(meta: dict, key: str) -> list[str]:
    value = meta.get(key)
    if value is None:
        return []
    if isinstance(value, list):
        return [str(v) for v in value]
    if isinstance(value, str):
        return [value]
    return [str(value)]


def parse_metadata(source: str) -> dict:
    m = re.search(r"/\*---(.*?)---\*/", source, re.S)
    if not m:
        return {}
    if yaml is not None:
        try:
            data = yaml.safe_load(m.group(1))
            if isinstance(data, dict):
                return data
        except Exception:
            pass
    return parse_meta_basic(source)


def expected_run_count(meta: dict) -> int:
    flags = set(meta_list(meta, "flags"))
    if flags & {"module", "raw", "noStrict", "onlyStrict"}:
        return 1
    return 2


def selected_variants(meta: dict) -> list[str]:
    flags = set(meta_list(meta, "flags"))
    if "module" in flags:
        return ["module"]
    if "raw" in flags or "noStrict" in flags:
        return ["sloppy"]
    if "onlyStrict" in flags:
        return ["strict"]
    return ["sloppy", "strict"]


def classify_exclusion(path: Path, rel: str, source: str, meta: dict):
    """Return (category, reason, detail) for an excluded file, or None."""
    if path.name.endswith("_FIXTURE.js"):
        return "fixture", "fixture", "_FIXTURE.js helper, not a standalone test"
    if rel.startswith("test/intl402/") or rel.startswith("test/staging/intl402/"):
        return ("feature-not-implemented", "feature:Intl402/full-Intl",
                "full ECMA-402 CLDR/Intl is out of scope (practical subset only)")

    flags = set(meta_list(meta, "flags"))
    includes = set(meta_list(meta, "includes"))
    features = set(meta_list(meta, "features"))

    if re.search(r"\$262\s*\.\s*agent\b", source) or "atomicsHelper.js" in includes:
        return "host-required", "$262.agent", "requires concurrent Test262 agent host API"
    # $262.IsHTMLDDA is implemented (rep50); see SUPPORTED_FEATURES.
    if re.search(r"\$262\s*\.\s*AbstractModuleSource\b", source):
        return ("host-required", "$262.AbstractModuleSource",
                "requires host %AbstractModuleSource% / source-phase modules")

    unsupported_flags = flags - SUPPORTED_FLAGS
    if unsupported_flags:
        return ("harness-limitation", "flag:" + ",".join(sorted(unsupported_flags)),
                "runner cannot configure the required agent [[CanBlock]] capability")
    if "raw" in flags and "async" in flags:
        return ("harness-limitation", "flag:raw+async",
                "raw tests forbid harness evaluation but async requires $DONE")

    unimplemented = features - SUPPORTED_FEATURES - set(HOST_FEATURES)
    if unimplemented:
        return ("feature-not-implemented",
                "feature:" + ",".join(sorted(unimplemented)),
                "Test262 feature flag(s) not implemented by CorvusJS")
    return None


def build_harness(test262: Path, meta: dict, preamble: str, done_harness: str):
    flags = set(meta_list(meta, "flags"))
    files = ["assert.js", "sta.js"]
    chunks = [preamble]
    if "async" in flags:
        chunks.append(done_harness)
    for name in meta_list(meta, "includes"):
        if name not in files:
            files.append(name)
    for name in files:
        path = test262 / "harness" / name
        if not path.is_file():
            return None, f"harness:missing-include:{name}"
        chunks.append(path.read_text(encoding="utf-8"))
    return "\n;\n".join(chunks), None


def categorize_failure(bucket: str, returncode: int | None, output: str) -> str:
    if bucket == "timeout":
        return "timeout"
    if bucket == "parse/compile":
        return "parse-error"
    if returncode is not None and returncode < 0:
        return "crash"
    if "Access violation" in output or "SIGSEGV" in output or \
            "Segmentation fault" in output:
        return "crash"
    if bucket.startswith("process:exit -"):
        return "crash"
    return "known-failure"


def classify(meta: dict, flags: set[str], returncode: int,
             output: str) -> tuple[bool, str, str]:
    if "negative" in meta:
        ok, bucket = classify_result(meta, returncode, output)
        return ok, bucket, ("passed" if ok else "known-failure")
    if "async" in flags:
        if "Test262:AsyncTestFailure" in output:
            return False, "async-failure", "known-failure"
        if returncode != 0:
            ok, bucket = classify_result(meta, returncode, output)
            return ok, bucket, categorize_failure(bucket, returncode, output)
        if "Test262:AsyncTestComplete" in output:
            return True, "pass-async", "passed"
        return False, "async-incomplete", "known-failure"
    ok, bucket = classify_result(meta, returncode, output)
    if ok:
        return True, bucket, "passed"
    return False, bucket, categorize_failure(bucket, returncode, output)


def first_line(output: str) -> str:
    return ((output or "").strip().splitlines() or [""])[0][:500]


def read_raw_text(path: Path) -> str:
    """Читает UTF-8 без universal-newline нормализации (CR/CRLF сохраняются).
    EN: Reads UTF-8 without universal-newline translation (CR/CRLF preserved)."""
    with path.open("r", encoding="utf-8", newline="") as fh:
        return fh.read()


def write_raw_text(path: Path, text: str) -> None:
    """Пишет UTF-8 без преобразования переводов строк.
    EN: Writes UTF-8 without newline translation."""
    with path.open("w", encoding="utf-8", newline="") as fh:
        fh.write(text)


def run_one(test262: Path, test_path: Path, meta: dict, rel: str,
            variant: str, timeout: float, preamble: str,
            done_harness: str) -> dict:
    features = sorted(set(meta_list(meta, "features")))
    supported = sorted(set(features) & SUPPORTED_FEATURES)
    try:
        source = read_raw_text(test_path)
        flags = set(meta_list(meta, "flags"))
        safe = re.sub(r"[^A-Za-z0-9_.-]+", "_", rel + "__" + variant)
        tmp_test = TMP_DIR / (safe + ".js")
        tmp_harness = TMP_DIR / (safe + ".harness.js")
        try:
            if "raw" in flags:
                write_raw_text(tmp_test, source)
                args = [str(ENGINE), str(tmp_test)]
            else:
                harness, err = build_harness(test262, meta, preamble,
                                             done_harness)
                if err:
                    return {"test": rel, "variant": variant, "status": "failed",
                            "category": "harness-limitation", "bucket": err,
                            "features": features,
                            "supported_features": supported,
                            "first_line": err}
                tmp_harness.write_text(harness, encoding="utf-8")
                if variant == "module":
                    # Module-goal tests must stay in place so relative
                    # imports and *_FIXTURE files resolve from their directory.
                    args = [str(ENGINE), "--test262-harness-module",
                            str(tmp_harness), str(test_path)]
                else:
                    if variant == "strict":
                        write_raw_text(tmp_test, '"use strict";\n' + source)
                    else:
                        write_raw_text(tmp_test, source)
                    # Pass the original Test262 test path as module referrer:
                    # non-module harness mode installs the file loader and
                    # resolves relative dynamic imports from the original
                    # test directory, while the temp copy may carry a strict
                    # prefix.
                    args = [str(ENGINE), "--test262-harness", str(tmp_harness),
                            str(tmp_test), str(test_path)]
            proc = subprocess.run(args, cwd=ROOT, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, text=True,
                                  timeout=timeout)
            output = proc.stdout or ""
            ok, bucket, category = classify(meta, flags, proc.returncode, output)
            return {
                "test": rel,
                "variant": variant,
                "status": "passed" if ok else "failed",
                "category": category,
                "bucket": bucket,
                "features": features,
                "supported_features": supported,
                "first_line": "" if ok else first_line(output),
            }
        finally:
            for tmp in (tmp_test, tmp_harness):
                try:
                    tmp.unlink()
                except OSError:
                    pass
    except subprocess.TimeoutExpired:
        return {"test": rel, "variant": variant, "status": "failed",
                "category": "timeout", "bucket": "timeout",
                "features": features,
                "supported_features": supported,
                "first_line": f"timeout after {timeout}s"}
    except Exception as e:
        return {"test": rel, "variant": variant, "status": "failed",
                "category": "harness-limitation", "bucket": "runner-error",
                "features": features,
                "supported_features": supported,
                "first_line": repr(e)[:300]}


def command_output(args: list[str]) -> str:
    try:
        p = subprocess.run(args, stdout=subprocess.PIPE,
                           stderr=subprocess.DEVNULL, text=True, timeout=10)
        return (p.stdout or "").strip()
    except Exception:
        return ""


def detect_fpc() -> str:
    """Определяет версию FPC из compile.sh ( приоритет ) или из PATH."""
    candidates = []
    compile_sh = ROOT / "compile.sh"
    if compile_sh.is_file():
        for line in compile_sh.read_text(encoding="utf-8").splitlines():
            m = re.match(r"\s*FPC=(\S+)", line)
            if m:
                candidates.append(m.group(1).strip("\"'"))
    candidates.append("fpc")
    for candidate in candidates:
        version = command_output([candidate, "-iV"])
        if version:
            return version
    return "unknown"


def git_info(test262: Path) -> dict:
    def git(*args):
        return command_output(["git", "-C", str(test262), *args])
    return {
        "commit": git("rev-parse", "HEAD"),
        "describe": git("describe", "--tags", "--always", "--dirty"),
        "commit_date": git("log", "-1", "--format=%cI"),
        "commit_subject": git("log", "-1", "--format=%s"),
        "dirty": bool(git("status", "--short")),
    }


def utcnow() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def display_path(path: Path) -> str:
    try:
        return str(path.resolve().relative_to(ROOT))
    except ValueError:
        return str(path)


def main() -> int:
    started = utcnow()
    t0 = dt.datetime.now(dt.timezone.utc)
    ap = argparse.ArgumentParser()
    ap.add_argument("--test262", type=Path,
                    default=Path(os.environ.get("TEST262_DIR", DEFAULT_TEST262)))
    ap.add_argument("--timeout", type=float, default=20.0)
    ap.add_argument("--jobs", type=int,
                    default=max(1, (os.cpu_count() or 4) // 2))
    ap.add_argument("--limit", type=int, default=0,
                    help="limit number of files matching filters")
    ap.add_argument("--only", default="",
                    help="only this exact Test262-relative test path")
    ap.add_argument("--feature", action="append", default=[],
                    help="only files containing this metadata feature (repeatable)")
    ap.add_argument("--flag", action="append", default=[],
                    help="only files containing this metadata flag (repeatable)")
    ap.add_argument("--include-all", action="store_true",
                    help="include out-of-scope tests (keep only fixtures excluded)")
    ap.add_argument("--out", type=Path,
                    default=ARTIFACTS_DIR / "report-full.json")
    ap.add_argument("--results-out", type=Path,
                    default=ARTIFACTS_DIR / "results-full.jsonl")
    ap.add_argument("--excluded-out", type=Path,
                    default=ARTIFACTS_DIR / "excluded-full.csv")
    ap.add_argument("--failures-out", type=Path,
                    default=ARTIFACTS_DIR / "failures-full.csv")
    ap.add_argument("--log-out", type=Path,
                    default=ARTIFACTS_DIR / "run-full.log")
    ap.add_argument("--fail-samples", type=int, default=100)
    ap.add_argument("--resume", action="store_true",
                    help="skip runs already recorded in --results-out")
    args = ap.parse_args()

    test262 = args.test262.resolve()
    if not (test262 / "test").is_dir():
        print(f"Test262 not found: {test262}", file=sys.stderr)
        return 2
    if not ENGINE.is_file():
        print("Build JScript first: ./compile.sh", file=sys.stderr)
        return 2
    if not HARNESS_262.is_file() or not HARNESS_DONE.is_file():
        print("Harness files missing in tests/test262/harness/", file=sys.stderr)
        return 2
    preamble = HARNESS_262.read_text(encoding="utf-8")
    done_harness = HARNESS_DONE.read_text(encoding="utf-8")

    for out_path in (args.out, args.results_out, args.excluded_out,
                     args.failures_out, args.log_out):
        out_path.parent.mkdir(parents=True, exist_ok=True)
    log_fh = args.log_out.open("w", encoding="utf-8")

    def flush_log() -> None:
        if not log_fh.closed:
            log_fh.flush()

    atexit.register(flush_log)

    def log(msg: str = "", flush: bool = False) -> None:
        print(msg, flush=flush)
        log_fh.write(msg + "\n")
        if flush:
            log_fh.flush()

    test262_info = git_info(test262)
    env_info = {
        "fpc": detect_fpc(),
        "os": platform.platform(),
        "uname": command_output(["uname", "-srmo"]),
        "python": platform.python_version(),
        "pyyaml": getattr(yaml, "__version__", None),
        "metadata_parser": ("PyYAML " + yaml.__version__) if yaml else "builtin",
        "cpu_count": os.cpu_count(),
    }
    command = " ".join([sys.executable, *sys.argv])
    filters = {
        "only": args.only or None,
        "features": args.feature,
        "flags": args.flag,
        "limit": args.limit or None,
        "include_all": args.include_all,
    }
    log(f"START {started}")
    log(f"command: {command}")
    log(f"test262: {test262}")
    log(f"test262_commit: {test262_info['commit']} "
        f"({test262_info['describe']}, dirty={test262_info['dirty']})")
    log(f"test262_commit_date: {test262_info['commit_date']}")
    log(f"fpc: {env_info['fpc']}")
    log(f"os: {env_info['os']} ({env_info['uname']})")
    log(f"python: {env_info['python']} metadata_parser={env_info['metadata_parser']}")
    log(f"jobs: {args.jobs} timeout: {args.timeout}s")
    if any((args.only, args.feature, args.flag, args.limit)):
        log(f"filters: {json.dumps(filters, ensure_ascii=False)}")

    TMP_DIR.mkdir(parents=True, exist_ok=True)
    all_tests = sorted((test262 / "test").rglob("*.js"))
    fixtures = sum(1 for p in all_tests if p.name.endswith("_FIXTURE.js"))
    selected = []
    excluded_records = []
    excluded_rows = []
    skipped = Counter()
    exclusion_categories = Counter()
    exclusion_details = Counter()
    feature_not_implemented = Counter()
    total_expected_runs = 0
    excluded_expected_runs = 0
    matched_files = 0
    filter_features = set(args.feature)
    filter_flags = set(args.flag)

    for path in all_tests:
        rel = str(path.relative_to(test262))
        if args.only and rel != args.only:
            continue
        try:
            source = read_raw_text(path)
        except UnicodeDecodeError:
            meta = {}
            reason = ("parse-error", "decode:utf-8", "source is not valid UTF-8")
        else:
            meta = parse_metadata(source)
            feats = set(meta_list(meta, "features"))
            flags = set(meta_list(meta, "flags"))
            if filter_features and not filter_features <= feats:
                continue
            if filter_flags and not filter_flags <= flags:
                continue
            reason = classify_exclusion(path, rel, source, meta)
        if args.include_all and reason and reason[0] != "fixture":
            reason = None
        if args.limit and matched_files >= args.limit:
            break
        matched_files += 1
        if not path.name.endswith("_FIXTURE.js"):
            total_expected_runs += expected_run_count(meta)

        if reason:
            category, detail, human = reason
            excluded_records.append({
                "test": rel,
                "status": "excluded",
                "category": category,
                "reason": detail,
                "detail": human,
                "features": sorted(set(meta_list(meta, "features"))),
            })
            excluded_rows.append({
                "path": rel,
                "reason": detail,
                "category": category,
                "detail": human,
                "features": ";".join(sorted(set(meta_list(meta, "features")))),
            })
            skipped[detail] += 1
            exclusion_categories[category] += 1
            exclusion_details[f"{category}:{detail}"] += 1
            if not path.name.endswith("_FIXTURE.js"):
                excluded_expected_runs += expected_run_count(meta)
            if category == "feature-not-implemented":
                if detail.startswith("feature:Intl402"):
                    feature_not_implemented["Intl402/full-Intl"] += 1
                else:
                    feats = meta_list(meta, "features")
                    counted = False
                    for feat in feats:
                        if feat not in SUPPORTED_FEATURES and \
                                feat not in HOST_FEATURES:
                            feature_not_implemented[feat] += 1
                            counted = True
                    if not counted:
                        feature_not_implemented[detail] += 1
            continue
        variants = selected_variants(meta)
        if not variants:
            category, detail, human = ("harness-limitation", "no-variant",
                                       "no runnable variant selected")
            excluded_records.append({
                "test": rel, "status": "excluded", "category": category,
                "reason": detail, "detail": human,
                "features": sorted(set(meta_list(meta, "features"))),
            })
            excluded_rows.append({
                "path": rel, "reason": detail, "category": category,
                "detail": human,
                "features": ";".join(sorted(set(meta_list(meta, "features")))),
            })
            skipped[detail] += 1
            exclusion_categories[category] += 1
            exclusion_details[f"{category}:{detail}"] += 1
            excluded_expected_runs += expected_run_count(meta)
            continue
        selected.append((path, meta, rel, variants))

    jobs = [(path, meta, rel, v)
            for path, meta, rel, variants in selected for v in variants]
    existing_results = []
    existing_keys = set()
    if args.resume and args.results_out.is_file():
        job_meta = {(rel, v): meta for _p, meta, rel, v in jobs}
        for line in args.results_out.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            try:
                d = json.loads(line)
            except Exception:
                continue
            if d.get("status") == "excluded":
                continue
            key = (d.get("path", ""), d.get("run", ""))
            if key in existing_keys:
                continue
            existing_keys.add(key)
            meta = job_meta.get(key, {})
            feats = sorted(set(meta_list(meta, "features")))
            status = d.get("status", "failed")
            bucket = d.get("error_type", "")
            if status == "passed":
                cat = "passed"
            elif bucket == "timeout":
                cat = "timeout"
            elif bucket == "parse/compile":
                cat = "parse-error"
            else:
                cat = "known-failure"
            existing_results.append({
                "test": key[0],
                "variant": key[1],
                "status": status,
                "category": cat,
                "bucket": bucket,
                "features": feats,
                "supported_features": sorted(set(feats) & SUPPORTED_FEATURES),
                "first_line": d.get("error_message", ""),
            })
        jobs = [job for job in jobs
                if (job[2], job[3]) not in existing_keys]
        log(f"resume: loaded {len(existing_results)} completed runs, "
            f"remaining jobs={len(jobs)}")
    log(f"total files={len(all_tests)} fixtures={fixtures} "
        f"expected runs={total_expected_runs}")
    log(f"matched files={matched_files} selected files={len(selected)} "
        f"runs={len(jobs)} excluded files={len(excluded_records)} "
        f"excluded expected runs={excluded_expected_runs}")
    log(f"exclusion categories={dict(exclusion_categories)}")
    log(f"scan finished, launching jobs={args.jobs} timeout={args.timeout}s",
        flush=True)

    excluded_rows.sort(key=lambda r: (r["path"], r["reason"]))
    with args.excluded_out.open("w", newline="", encoding="utf-8") as fh:
        w = csv.DictWriter(fh, fieldnames=["path", "reason", "category"])
        w.writeheader()
        for row in excluded_rows:
            w.writerow({
                "path": row["path"],
                "reason": row["reason"],
                "category": row["category"],
            })

    results = []
    if args.resume and args.results_out.is_file():
        results = list(existing_results)
    with args.results_out.open("w", encoding="utf-8") as results_fh, \
            args.failures_out.open("w", newline="", encoding="utf-8") as fail_fh:
        fail_writer = csv.DictWriter(
            fail_fh, fieldnames=["path", "run", "error_type", "error_message",
                                 "repro_hint"])
        fail_writer.writeheader()
        for rec in excluded_records:
            results_fh.write(json.dumps({
                "path": rec["test"],
                "run": "",
                "status": "excluded",
                "error_type": rec["category"],
                "error_message": rec["reason"],
            }, ensure_ascii=False) + "\n")
        for rec in results:
            results_fh.write(json.dumps({
                "path": rec["test"],
                "run": rec["variant"],
                "status": rec["status"],
                "error_type": rec["bucket"] if rec["status"] != "passed" else "",
                "error_message": rec["first_line"] if rec["status"] != "passed" else "",
            }, ensure_ascii=False) + "\n")
            if rec["status"] != "passed":
                fail_writer.writerow({
                    "path": rec["test"],
                    "run": rec["variant"],
                    "error_type": rec["bucket"],
                    "error_message": rec["first_line"],
                    "repro_hint": (
                        f"python3 tests/test262/run_full.py --test262 {test262} "
                        f"--only {rec['test']} --jobs 1 --timeout {args.timeout}"
                    ),
                })
        results_fh.flush()
        fail_fh.flush()

        def store_result(rec: dict) -> None:
            results.append(rec)
            failed_rec = rec["status"] != "passed"
            results_fh.write(json.dumps({
                "path": rec["test"],
                "run": rec["variant"],
                "status": rec["status"],
                "error_type": rec["bucket"] if failed_rec else "",
                "error_message": rec["first_line"] if failed_rec else "",
            }, ensure_ascii=False) + "\n")
            if failed_rec:
                fail_writer.writerow({
                    "path": rec["test"],
                    "run": rec["variant"],
                    "error_type": rec["bucket"],
                    "error_message": rec["first_line"],
                    "repro_hint": (
                        f"python3 tests/test262/run_full.py --test262 {test262} "
                        f"--only {rec['test']} --jobs 1 --timeout {args.timeout}"
                    ),
                })
            results_fh.flush()
            fail_fh.flush()

        max_pending = max(1, args.jobs)
        total_target = len(results) + len(jobs)
        pending: dict[concurrent.futures.Future, int] = {}
        next_job = 0
        last_logged = len(results)
        with concurrent.futures.ThreadPoolExecutor(
                max_workers=args.jobs) as ex:
            while next_job < len(jobs) or pending:
                while next_job < len(jobs) and len(pending) < max_pending:
                    p, meta, rel, v = jobs[next_job]
                    fut = ex.submit(run_one, test262, p, meta, rel, v,
                                    args.timeout, preamble, done_harness)
                    pending[fut] = next_job
                    next_job += 1
                done, _ = concurrent.futures.wait(
                    pending, return_when=concurrent.futures.FIRST_COMPLETED)
                for fut in done:
                    pending.pop(fut)
                    store_result(fut.result())
                if len(results) - last_logged >= 500 or \
                        (len(results) == total_target and
                         len(results) > last_logged):
                    log(f"[{utcnow()}] {len(results)}/{len(jobs)}", flush=True)
                    last_logged = len(results)

    results.sort(key=lambda r: (r["test"], r["variant"]))
    passed = [r for r in results if r["status"] == "passed"]
    failed = [r for r in results if r["status"] != "passed"]
    failure_buckets = Counter(r["bucket"] for r in failed)
    run_categories = Counter(r["category"] for r in results)
    failed_tests = {r["test"] for r in failed}
    file_total = len({r["test"] for r in results})
    files_all_passed = file_total - len(failed_tests)
    files_with_failure = len(failed_tests)

    known_by_feature = defaultdict(lambda: {"runs": 0, "tests": set(),
                                            "buckets": Counter(),
                                            "examples": []})
    base_known = {"runs": 0, "tests": set(), "buckets": Counter(),
                  "examples": []}
    for r in failed:
        if r["category"] != "known-failure":
            continue
        feats = [f for f in r.get("supported_features", [])
                 if f in SUPPORTED_FEATURES]
        if not feats:
            base_known["runs"] += 1
            base_known["tests"].add(r["test"])
            base_known["buckets"][r["bucket"]] += 1
            if len(base_known["examples"]) < 5:
                base_known["examples"].append(r["test"])
        for feat in feats:
            entry = known_by_feature[feat]
            entry["runs"] += 1
            entry["tests"].add(r["test"])
            entry["buckets"][r["bucket"]] += 1
            if len(entry["examples"]) < 5:
                entry["examples"].append(r["test"])

    known_by_feature_out = {}
    for feat, entry in sorted(known_by_feature.items(),
                              key=lambda kv: (-kv[1]["runs"], kv[0])):
        known_by_feature_out[feat] = {
            "failed_runs": entry["runs"],
            "failed_tests": len(entry["tests"]),
            "buckets": dict(entry["buckets"].most_common()),
            "examples": entry["examples"],
        }
    known_base_out = {
        "failed_runs": base_known["runs"],
        "failed_tests": len(base_known["tests"]),
        "buckets": dict(base_known["buckets"].most_common()),
        "examples": base_known["examples"],
    }

    exclusion_breakdown = {c: 0 for c in STATUS_CATEGORY_ORDER}
    for c, n in exclusion_categories.items():
        exclusion_breakdown[c] = exclusion_breakdown.get(c, 0) + n
    run_category_breakdown = {c: 0 for c in STATUS_CATEGORY_ORDER}
    run_category_breakdown["passed"] = 0
    for c, n in run_categories.items():
        run_category_breakdown[c] = run_category_breakdown.get(c, 0) + n

    finished = utcnow()
    t1 = dt.datetime.now(dt.timezone.utc)
    duration = (t1 - t0).total_seconds()
    feature_reference = (
        "https://github.com/tc39/test262/blob/"
        f"{test262_info['commit']}/features.txt"
        if test262_info["commit"] else
        "https://github.com/tc39/test262/blob/main/features.txt"
    )
    report = {
        "test262": {
            "path": str(test262),
            **test262_info,
            "features_reference": feature_reference,
        },
        "environment": env_info,
        "command": command,
        "reproduce": command,
        "filters": filters,
        "started_at": started,
        "finished_at": finished,
        "duration_seconds": round(duration, 3),
        "totals": {
            "total_files": len(all_tests),
            "fixtures": fixtures,
            "total_non_fixture_files": len(all_tests) - fixtures,
            "total_expected_runs": total_expected_runs,
            "matched_files": matched_files,
            "selected_files": len(selected),
            "excluded_files": len(excluded_records),
            "excluded_non_fixture_files": sum(
                1 for r in excluded_records if r["category"] != "fixture"),
            "excluded_expected_runs": excluded_expected_runs,
            "runs": len(results),
            "passed_runs": len(passed),
            "failed_runs": len(failed),
            "files_with_runs": file_total,
            "files_all_passed": files_all_passed,
            "files_with_failures": files_with_failure,
        },
        "exclusion_categories": dict(exclusion_categories.most_common()),
        "exclusion_breakdown": exclusion_breakdown,
        "exclusion_details": dict(exclusion_details.most_common()),
        "feature_not_implemented": dict(feature_not_implemented.most_common()),
        "run_categories": dict(run_categories.most_common()),
        "run_category_breakdown": run_category_breakdown,
        "failure_buckets": dict(failure_buckets.most_common()),
        "known_failure_by_feature": known_by_feature_out,
        "known_failure_base_no_feature": known_base_out,
        "artifacts": {
            "report": display_path(args.out),
            "results_jsonl": display_path(args.results_out),
            "excluded_csv": display_path(args.excluded_out),
            "failures_csv": display_path(args.failures_out),
            "run_log": display_path(args.log_out),
        },
        "fail_samples": failed[:args.fail_samples],
    }
    args.out.write_text(json.dumps(report, indent=2, ensure_ascii=False),
                        encoding="utf-8")

    log(f"\n[{finished}] SUMMARY")
    log(f"files passed all runs: {files_all_passed}/{file_total}")
    log(f"files with failures:   {files_with_failure}")
    log(f"runs passed:           {len(passed)}/{len(results)}")
    log(f"runs failed:           {len(failed)}")
    log(f"excluded files:        {len(excluded_records)}/{len(all_tests)}")
    log(f"exclusion categories:  {dict(exclusion_categories)}")
    log(f"exclusion breakdown:   {exclusion_breakdown}")
    log(f"run categories:        {dict(run_categories)}")
    log(f"run breakdown:         {run_category_breakdown}")
    log("failure buckets:")
    for k, v in failure_buckets.most_common():
        log(f"  {k}: {v}")
    log("top known-failure features:")
    for feat, entry in list(known_by_feature_out.items())[:20]:
        log(f"  {feat}: runs={entry['failed_runs']} "
            f"tests={entry['failed_tests']}")
    log(f"report: {args.out}")
    log(f"results: {args.results_out}")
    log(f"excluded: {args.excluded_out}")
    log(f"failures: {args.failures_out}")
    log(f"log: {args.log_out}")
    log(f"finished={finished} duration={duration:.1f}s")
    log(f"END {finished}")
    log_fh.close()
    return 0 if not failed else 1


if __name__ == "__main__":
    raise SystemExit(main())
