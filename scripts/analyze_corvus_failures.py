#!/usr/bin/env python3
"""Классификация провалов CorvusJS по реальным результатам полного Test262."""
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

BASE = Path(__file__).resolve().parent.parent
RESULT = BASE / "tmp/test262_compare/full_run_20260505/corvus/corvus/results.jsonl"

PATTERNS = [
    ("immutable ArrayBuffer", r"immutable|sliceToImmutable|resize|resizable.*immutable"),
    ("$262.createRealm / host-required", r"createRealm|AbstractModuleSource|__corvusStub"),
    ("RegExp UCD/generated property escapes", r"property-escapes/generated|unicode-property|v-flag"),
    ("Promise.allKeyed / ES2025", r"Promise/allKeyed|Promise\.allKeyed"),
    ("Atomics.pause / ES2025", r"Atomics/pause|Atomics\.pause"),
    ("Temporal (ES2026+, out of scope)", r"Temporal|toTemporalInstant"),
    ("Iterator helpers / ES2025", r"Iterator/|Iterator\.from|Iterator\.zip|Iterator\.concat"),
    ("Set methods / ES2025", r"Set\.prototype\.(union|intersection|difference|symmetricDifference|isSubsetOf|isSupersetOf|isDisjointFrom)"),
    ("JSON.rawJSON / JSON.parse source", r"JSON/rawJSON|JSON\.rawJSON|reviver-context|reviver-call-args"),
    ("RegExp legacy accessors", r"legacy-accessors"),
    ("Proxies / Reflect", r"Proxy|Reflect/"),
    ("WeakRef / FinalizationRegistry", r"WeakRef|FinalizationRegistry"),
    ("SharedArrayBuffer / Atomics", r"SharedArrayBuffer|Atomics/"),
    ("Modules / import / import attributes", r"module|import-attributes|import\.meta"),
]

ERROR_CLASSES = [
    ("TypeError: value is not a function", r"value is not a function"),
    ("TypeError: cannot read property of null/undefined", r"cannot read property of null/undefined"),
    ("TypeError: cannot convert null or undefined to object", r"cannot convert null or undefined to object"),
    ("Test262Error: $262.createRealm unavailable", r"\$262\.createRealm unavailable"),
    ("Test262Error: assertion mismatch", r"Expected|assert|SameValue|Method must exist|should be"),
    ("SyntaxError", r"^SyntaxError"),
    ("timeout", r"^timeout"),
    ("other", r".*"),
]

FAIL_BUCKETS = {"assertion", "runtime", "parse/compile", "timeout", "crash",
                "async-failure", "async-incomplete", "negative-expected-error",
                "negative-wrong-type:Test262Error", "negative-wrong-type:SyntaxError",
                "negative-wrong-type:ReferenceError", "negative-wrong-type:EvalError",
                "negative-wrong-type:RangeError", "negative-wrong-type:TypeError"}


def main():
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else RESULT
    rows = [json.loads(line) for line in open(path, encoding="utf-8")]
    fails = [r for r in rows if r["bucket"] in FAIL_BUCKETS]
    print(f"total={len(rows)} failed={len(fails)}")
    print("\n== buckets ==")
    for k, v in Counter(r["bucket"] for r in fails).most_common():
        print(f"  {v:6d} {k}")
    print("\n== editions ==")
    for k, v in Counter(r.get("edition", "?") for r in fails).most_common():
        print(f"  {v:6d} {k}")
    print("\n== first_line classes ==")
    for name, pat in ERROR_CLASSES:
        items = [r for r in fails if re.search(pat, r.get("first_line", ""), re.I)]
        if items:
            print(f"  {len(items):6d} {name}")
    print("\n== area patterns (non-exclusive) ==")
    for name, pat in PATTERNS:
        items = [r for r in fails if re.search(pat, r["test"] + " " + r.get("first_line", ""), re.I)]
        if items:
            print(f"  {len(items):6d} {name}")
    print("\n== top directories ==")
    dirs = Counter("/".join(r["test"].split("/")[:4]) for r in fails)
    for k, v in dirs.most_common(40):
        print(f"  {v:6d} {k}")


if __name__ == "__main__":
    main()
