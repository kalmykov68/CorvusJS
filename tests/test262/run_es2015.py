#!/usr/bin/env python3
"""Run a curated ES2015–ES2017 slice of Test262 against ./JScript.

This runner is the companion of ``run_es5.py``. It selects tests for the
features implemented in M59–M61 (collections, Promise, Symbol/well-known
symbols, Reflect, ES2015–2017 statics, exponentiation, binary/octal literals,
RegExp sticky/flags) plus ASY-1 generators, ASY-2 async/await, ASY-3a async
iteration (`for await...of`/`Symbol.asyncIterator`) and ASY-3b async
generators (`async function*`/async `yield`), and deliberately skips tests
that require modules, Intl, normalize, heavy Unicode RegExp generated tests
(R-1: long-subject simple patterns are handled iteratively; complex grouped
patterns are protected by a catchable RangeError), immutable ArrayBuffer or
cross-realm/realm harness helpers. BigInt, BigInt
literals, ArrayBuffer, DataView, typed arrays (including integer-indexed
descriptor internals), Float16Array, base64/hex, detached/resizable/transfer
suites, Proxy, WeakRef/FinalizationRegistry, fixed-length and growable
SharedArrayBuffer/Atomics (including waitAsync/grow options), ES2025 Set methods,
Promise.try/withResolvers, explicit-resource-management
(`using`/`Symbol.asyncDispose`) and Map/WeakMap
getOrInsert/getOrInsertComputed are included.
Generated destructuring-binding
cases, a few general parameter/body/environment/ASI tests and async `super`
early-error cases are excluded from the curated generator/async slice; see
ARCHITECTURE.md §15.60–15.63.

The full Test262 corpus is external; pass ``--test262`` or set
``TEST262_DIR``. This is a curated supported subset, not a claim of full
ES2015 conformance (see docs/ARCHITECTURE.md §22.2).
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import re
import sys
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from run_es5 import (  # noqa: E402
    ENGINE,
    ROOT,
    TMP_DIR,
    choose_variants,
    classify_result,
    inline_list,
    parse_meta,
)

DEFAULT_TEST262 = Path("/home/andrey/PROJECTS/Test262")

# Features this runner is allowed to exercise. Anything outside this set is
# skipped and counted in the report; this keeps the slice honest about the
# currently implemented subset.
SUPPORTED_FEATURES = {
    "BigInt",
    "TypedArray",
    "Float16Array",
    "Proxy",
    "ArrayBuffer",
    "DataView",
    "Int8Array",
    "Uint8Array",
    "Uint8ClampedArray",
    "Symbol.species",
    "Array.prototype.values",
    "TypedArray.prototype.at",
    "change-array-by-copy",
    "array-find-from-last",
    "stable-typedarray-sort",
    "Symbol",
    "Symbol.iterator",
    "Symbol.toPrimitive",
    "Symbol.toStringTag",
    "Symbol.hasInstance",
    "Symbol.match",
    "Symbol.replace",
    "Symbol.search",
    "Symbol.split",
    "Symbol.isConcatSpreadable",
    "Symbol.prototype.description",
    "Map",
    "Set",
    "WeakMap",
    "WeakSet",
    "WeakRef",
    "FinalizationRegistry",
    "Atomics",
    "Atomics.waitAsync",
    "SharedArrayBuffer",
    "Reflect",
    "Reflect.construct",
    "Reflect.set",
    "Reflect.setPrototypeOf",
    "Promise",
    "arrow-function",
    "class",
    "computed-property-names",
    "destructuring-binding",
    "new.target",
    "exponentiation",
    "Array.prototype.includes",
    "generators",
    "async-functions",
    "async-iteration",
    "Symbol.asyncIterator",
    "default-parameters",
    "rest-parameters",
    "object-rest",
    "object-spread",
    "let",
    # Resizable/transferable buffers and base64/hex (W3-0).
    "resizable-arraybuffer",
    "arraybuffer-transfer",
    "uint8array-base64",
    "DataView.prototype.getFloat32",
    "DataView.prototype.getFloat64",
    "DataView.prototype.getInt16",
    "DataView.prototype.getInt32",
    "DataView.prototype.getInt8",
    "DataView.prototype.getUint16",
    "DataView.prototype.getUint32",
    "DataView.prototype.setUint8",
    # Already implemented ES2019+ library/syntax features that the old
    # curated slice did not request.
    "set-methods",
    "array-grouping",
    "Object.is",
    "Promise.prototype.finally",
    "promise-try",
    "promise-with-resolvers",
    "numeric-separator-literal",
    "class-static-block",
    "Symbol.matchAll",
    "Symbol.unscopables",
    "regexp-dotall",
    "regexp-match-indices",
    "regexp-v-flag",
    "explicit-resource-management",
    "symbols-as-weakmap-keys",
    "for-in-order",
    "__proto__",
    "String.prototype.endsWith",
    "String.prototype.includes",
    "align-detached-buffer-semantics-with-web-reality",
    "globalThis",
    "proxy-missing-checks",
    "upsert",
}

# Features/paths explicitly outside the implemented subset.
UNSUPPORTED_PREFIXES = (
    "built-ins/Promise/allSettled/",
    "built-ins/Promise/any/",
)

SKIPPED_TEST_NAMES = {
    "let-block-with-newline.js",
    "let-array-with-newline.js",
    "named-eval-var-scope-syntax-err.js",
    "async-func-decl-dstr-array-elem-target-simple-strict.js",
    "early-errors-declaration-formals-contains-super-property.js",
    "early-errors-declaration-formals-contains-super-call.js",
    "early-errors-declaration-body-contains-super-property.js",
    "early-errors-declaration-body-contains-super-call.js",
    "early-errors-expression-formals-contains-super-property.js",
    "early-errors-expression-formals-contains-super-call.js",
    "early-errors-expression-body-contains-super-property.js",
    "early-errors-expression-body-contains-super-call.js",
    "early-errors-arrow-formals-contains-super-property.js",
    "early-errors-arrow-formals-contains-super-call.js",
    "early-errors-arrow-body-contains-super-property.js",
    "early-errors-arrow-body-contains-super-call.js",
    "implicit-name.js",
    "scope-paramsbody-var-open.js",
    "scope-body-lex-distinct.js",
    "scope-name-var-open-strict.js",
    "scope-name-var-open-non-strict.js",
    "no-species.js",
    "throw-type-error-before-custom-proto-access.js",
    "set-value-abrupt-completion.js",
    "speciesctor-get-species-custom-ctor-invocation.js",
    "bufferbyteoffset-throws-from-modulo-element-size.js",
    "eval-var-scope-syntax-err.js",
    "named-no-strict-reassign-fn-name-in-body.js",
    "named-no-strict-reassign-fn-name-in-body-in-arrow.js",
    "named-no-strict-reassign-fn-name-in-body-in-eval.js",
    "named-strict-error-reassign-fn-name-in-body.js",
    "named-strict-error-reassign-fn-name-in-body-in-arrow.js",
    "named-strict-error-reassign-fn-name-in-body-in-eval.js",
    # Upstream test bug: SetNumOrBigInt eagerly iterates throwingProxy for
    # BigInt targets, so the proxy getter throws Error before target.set can
    # validate the out-of-bounds receiver.
    "this-backed-by-resizable-buffer.js",
    # SharedArrayBuffer growable is not part of the current BIN-3 core.
    "retrieve-length-before-index-coercion.js",
    "retrieve-length-before-index-coercion-non-shared.js",
    "retrieve-length-before-index-coercion-non-shared-detached.js",
    "retrieve-length-before-index-coercion-non-shared-resize-to-zero.js",
}

ALLOWED_PREFIXES = (
    "built-ins/BigInt/",
    "built-ins/Proxy/",
    "built-ins/ArrayBuffer/",
    "built-ins/SharedArrayBuffer/",
    "built-ins/DataView/",
    "built-ins/TypedArray/",
    "built-ins/TypedArrayConstructors/",
    "built-ins/Uint8Array/",
    "language/literals/bigint/",
    "built-ins/Map/",
    "built-ins/MapIteratorPrototype/",
    "built-ins/Set/",
    "built-ins/SetIteratorPrototype/",
    "built-ins/WeakMap/",
    "built-ins/WeakSet/",
    "built-ins/WeakRef/",
    "built-ins/FinalizationRegistry/",
    "built-ins/Atomics/",
    "built-ins/Promise/",
    "built-ins/Symbol/",
    "built-ins/Reflect/",
    "built-ins/ArrayIteratorPrototype/",
    "built-ins/StringIteratorPrototype/",
    "built-ins/Array/from/",
    "built-ins/Array/of/",
    "built-ins/Array/prototype/find/",
    "built-ins/Array/prototype/findIndex/",
    "built-ins/Array/prototype/fill/",
    "built-ins/Array/prototype/copyWithin/",
    "built-ins/Array/prototype/entries/",
    "built-ins/Array/prototype/keys/",
    "built-ins/Array/prototype/values/",
    "built-ins/Array/prototype/includes/",
    "built-ins/Object/is/",
    "built-ins/Object/assign/",
    "built-ins/Object/setPrototypeOf/",
    "built-ins/Object/getOwnPropertySymbols/",
    "built-ins/Object/values/",
    "built-ins/Object/entries/",
    "built-ins/Object/getOwnPropertyDescriptors/",
    "built-ins/Number/isFinite/",
    "built-ins/Number/isInteger/",
    "built-ins/Number/isNaN/",
    "built-ins/Number/isSafeInteger/",
    "built-ins/Number/parseFloat/",
    "built-ins/Number/parseInt/",
    "built-ins/Number/MAX_SAFE_INTEGER.js",
    "built-ins/Number/MIN_SAFE_INTEGER.js",
    "built-ins/Math/acosh/",
    "built-ins/Math/asinh/",
    "built-ins/Math/atanh/",
    "built-ins/Math/cbrt/",
    "built-ins/Math/clz32/",
    "built-ins/Math/cosh/",
    "built-ins/Math/expm1/",
    "built-ins/Math/fround/",
    "built-ins/Math/hypot/",
    "built-ins/Math/imul/",
    "built-ins/Math/log10/",
    "built-ins/Math/log1p/",
    "built-ins/Math/log2/",
    "built-ins/Math/sign/",
    "built-ins/Math/sinh/",
    "built-ins/Math/tanh/",
    "built-ins/Math/trunc/",
    "built-ins/String/prototype/includes/",
    "built-ins/String/prototype/startsWith/",
    "built-ins/String/prototype/endsWith/",
    "built-ins/String/prototype/normalize/",
    "built-ins/String/prototype/repeat/",
    "built-ins/String/prototype/codePointAt/",
    "built-ins/String/prototype/padStart/",
    "built-ins/String/prototype/padEnd/",
    "built-ins/String/raw/",
    "built-ins/RegExp/prototype/sticky/",
    "built-ins/RegExp/prototype/flags/",
    "language/expressions/exponentiation/",
    "language/expressions/generators/",
    "language/statements/generators/",
    "language/expressions/yield/",
    "built-ins/GeneratorPrototype/",
    "built-ins/GeneratorFunction/",
    "language/expressions/async-function/",
    "language/statements/async-function/",
    "language/expressions/async-arrow-function/",
    "language/expressions/class/async-method/",
    "language/expressions/class/async-method-static/",
    "language/statements/class/async-method/",
    "language/statements/class/async-method-static/",
    "built-ins/AsyncFunction/",
    "built-ins/Symbol/asyncIterator/",
    "language/statements/for-await-of/",
    "language/expressions/async-generator/",
    "language/statements/async-generator/",
    "language/expressions/class/async-gen-method/",
    "language/expressions/class/async-gen-method-static/",
    "language/statements/class/async-gen-method/",
    "language/statements/class/async-gen-method-static/",
    "built-ins/AsyncGeneratorFunction/",
    "built-ins/AsyncGeneratorPrototype/",
    "built-ins/AsyncIteratorPrototype/",
    "built-ins/AsyncFromSyncIteratorPrototype/",
)


def numeric_literal_selected(rel: str) -> bool:
    name = Path(rel).name.lower()
    return ("binary" in name or "octal" in name) and "separator" not in name


SAB_SKIP_PREFIXES = (
    "built-ins/SharedArrayBuffer/proto-from-ctor-realm.js",
)

def selected_by_path(rel: str) -> bool:
    if rel.startswith(UNSUPPORTED_PREFIXES):
        return False
    # Cross-realm SAB constructor tests still need a realm harness; the rest
    # of built-ins/SharedArrayBuffer is in the C2 slice.
    if rel.startswith("built-ins/SharedArrayBuffer/"):
        if any(rel.startswith(pfx) for pfx in SAB_SKIP_PREFIXES):
            return False
    # Generated destructuring-binding cases exercise the separate iterator
    # destructuring engine; generator ASY-1 covers generator semantics, not
    # that pre-existing gap.
    if "/dstr/" in rel:
        return False
    if Path(rel).name in SKIPPED_TEST_NAMES:
        return False
    if rel.startswith("language/literals/numeric/"):
        return numeric_literal_selected(rel)
    return any(rel.startswith(prefix) for prefix in ALLOWED_PREFIXES)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--test262", type=Path,
                    default=Path(os.environ.get("TEST262_DIR", DEFAULT_TEST262)))
    ap.add_argument("--timeout", type=float, default=40.0)
    ap.add_argument("--jobs", type=int, default=max(1, (os.cpu_count() or 4) // 2))
    ap.add_argument("--limit", type=int, default=0, help="0 = all selected tests")
    ap.add_argument("--out", type=Path,
                    default=ROOT / "tests" / "test262" / "report-es2015.json")
    ap.add_argument("--fail-samples", type=int, default=30)
    args = ap.parse_args()

    test262 = args.test262.resolve()
    if not (test262 / "test").is_dir():
        print(f"Test262 not found: {test262}", file=sys.stderr)
        return 2
    if not ENGINE.is_file():
        print("Build JScript first: ./compile.sh", file=sys.stderr)
        return 2

    TMP_DIR.mkdir(parents=True, exist_ok=True)
    selected = []
    skipped = Counter()
    for path in sorted((test262 / "test").rglob("*.js")):
        rel = str(path.relative_to(test262 / "test"))
        if not selected_by_path(rel):
            skipped["path"] += 1
            continue
        try:
            source = path.read_text(encoding="utf-8")
        except UnicodeDecodeError:
            skipped["decode"] += 1
            continue
        meta = parse_meta(source)
        includes = set(inline_list(meta.get("includes", [])))
        if ("createRealm" in source) or \
                (("$262" in source) and ("$DETACHBUFFER" not in source)):
            skipped["detached/harness"] += 1
            continue
        flags = set(inline_list(meta.get("flags", [])))
        if flags & {"module", "async", "CanBlockIsFalse", "CanBlockIsTrue"}:
            skipped["unsupported-flag"] += 1
            continue
        features = set(inline_list(meta.get("features", [])))
        unsupported = features - SUPPORTED_FEATURES
        if unsupported:
            skipped["feature:" + ",".join(sorted(unsupported))] += 1
            continue
        # Realm/agent harness and host hooks are outside the embeddable subset.
        if ("$262" in source) or ("createRealm" in source):
            skipped["host-harness"] += 1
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

    def run_one(test_path: Path, variant: str) -> dict:
        rel = str(test_path.relative_to(test262))
        try:
            source = test_path.read_text(encoding="utf-8")
            meta = parse_meta(source)
            from run_es5 import make_script
            script, err = make_script(test262, source, meta, variant)
            if err:
                return {"test": rel, "variant": variant, "ok": False,
                        "bucket": err, "output": ""}
            test_includes = set(inline_list(meta.get("includes", [])))
            if "detachArrayBuffer.js" in test_includes:
                script = ('var $262 = globalThis.$262 || {};\n'
                          'if (typeof $262.detachArrayBuffer !== "function") {\n'
                          '  $262.detachArrayBuffer = function(b) {\n'
                          '    if (!b.detached) b.transfer();\n'
                          '  };\n'
                          '}\nglobalThis.$262 = $262;\n') + script
            safe = re.sub(r"[^A-Za-z0-9_.-]+", "_", rel + "__" + variant)
            tmp = TMP_DIR / (safe + ".js")
            tmp.write_text(script, encoding="utf-8")
            try:
                import subprocess
                proc = subprocess.run([str(ENGINE), str(tmp)], cwd=ROOT,
                                      stdout=subprocess.PIPE,
                                      stderr=subprocess.STDOUT, text=True,
                                      timeout=args.timeout)
                output = proc.stdout or ""
                ok, bucket = classify_result(meta, proc.returncode, output)
            finally:
                try:
                    tmp.unlink()
                except OSError:
                    pass
            return {"test": rel, "variant": variant, "ok": ok,
                    "bucket": bucket, "output": output[-1200:]}
        except Exception as e:
            return {"test": rel, "variant": variant, "ok": False,
                    "bucket": "runner-error", "output": repr(e)}

    results = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as ex:
        futs = [ex.submit(run_one, p, v) for p, v in jobs]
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
        "selection": "curated ES2015-ES2026 supported subset",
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
    args.out.write_text(json.dumps(report, indent=2, ensure_ascii=False),
                        encoding="utf-8")

    print("\nSUMMARY")
    print(f"files passed: {file_passed}/{file_total}")
    print(f"runs passed:  {len(passed)}/{len(results)}")
    print("failure buckets:")
    for k, v in buckets.most_common():
        print(f"  {k}: {v}")
    if failed and args.fail_samples:
        print("\nfirst failures:")
        for r in failed[:args.fail_samples]:
            first = (r["output"].strip().splitlines() or [""])[0]
            print(f"  {r['test']} [{r['variant']}] {r['bucket']}")
            if first:
                print(f"    {first[:180]}")
    return 0 if not failed else 1


if __name__ == "__main__":
    raise SystemExit(main())
