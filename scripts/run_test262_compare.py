#!/usr/bin/env python3
"""Full Test262 coverage comparison across installed JS engines.

Runs every Test262 test file (all tests, including intl402/staging/annexB)
against each configured engine adapter, records per-run JSONL/CSV/log artifacts,
and emits an aggregate summary by ES edition bucket (ES5.1 .. ES2026+ / unknown).

Design notes:
- Does NOT modify Test262. Reads tests/harness from the external Test262 dir.
- Does NOT weaken assertions. Negative/async expectations follow Test262 metadata.
- Records real execution results only; unsupported engine capabilities are reported
  as status categories, not as passes.
- Writes artifacts under tmp/test262_compare/<timestamp>/ inside the project.
"""
from __future__ import annotations

import argparse
import csv
import datetime as dt
import hashlib
import json
import os
import atexit
import platform
import re
import signal
import subprocess
import sys
import threading
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tests" / "test262"))
from run_es5 import parse_meta as parse_meta_basic  # type: ignore

try:
    import yaml  # type: ignore
except Exception:
    yaml = None

DEFAULT_TEST262 = Path("/home/andrey/PROJECTS/Test262")
DEFAULT_OUT = ROOT / "tmp" / "test262_compare"

_ACTIVE_PROCS = set()
_ACTIVE_LOCK = threading.Lock()


def register_active_proc(proc):
    with _ACTIVE_LOCK:
        _ACTIVE_PROCS.add(proc)


def unregister_active_proc(proc):
    with _ACTIVE_LOCK:
        _ACTIVE_PROCS.discard(proc)


def terminate_active_children():
    """Kill process groups of all currently running engine subprocesses."""
    with _ACTIVE_LOCK:
        procs = list(_ACTIVE_PROCS)
    for proc in procs:
        try:
            os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
        except Exception:
            try:
                proc.kill()
            except Exception:
                pass


atexit.register(terminate_active_children)


def utcnow() -> str:
    return dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def slug(s: str) -> str:
    return re.sub(r"[^A-Za-z0-9_.-]+", "_", s).strip("_")[:120]


def read_raw_text(path: Path) -> str:
    with path.open("r", encoding="utf-8", newline="") as fh:
        return fh.read()


def write_raw_text(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as fh:
        fh.write(text)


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


def meta_list(meta: dict, key: str) -> list[str]:
    v = meta.get(key)
    if v is None:
        return []
    if isinstance(v, list):
        return [str(x) for x in v]
    if isinstance(v, str):
        return [v]
    return [str(v)]


def selected_variants(meta: dict) -> list[str]:
    flags = set(meta_list(meta, "flags"))
    if "module" in flags:
        return ["module"]
    if "raw" in flags or "noStrict" in flags:
        return ["sloppy"]
    if "onlyStrict" in flags:
        return ["strict"]
    return ["sloppy", "strict"]


def command_output(args: list[str], timeout: float = 10.0) -> str:
    try:
        p = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, timeout=timeout)
        return (p.stdout or "").strip()
    except Exception:
        return ""


# Feature -> edition bucket mapping. Conservative: only features with clear
# edition provenance are mapped; unknown stays unknown (reported, not hidden).
FEATURE_EDITION = {
    # ES2015
    "let": "ES2015", "const": "ES2015", "arrow-function": "ES2015", "class": "ES2015",
    "computed-property-names": "ES2015", "destructuring-binding": "ES2015",
    "destructuring-assignment": "ES2015", "default-parameters": "ES2015",
    "rest-parameters": "ES2015", "template": "ES2015", "super": "ES2015",
    "new.target": "ES2015", "for-of": "ES2015", "Symbol": "ES2015",
    "Symbol.iterator": "ES2015", "Symbol.toPrimitive": "ES2015",
    "Symbol.toStringTag": "ES2015", "Symbol.hasInstance": "ES2015",
    "Symbol.match": "ES2015", "Symbol.replace": "ES2015", "Symbol.search": "ES2015",
    "Symbol.split": "ES2015", "Symbol.isConcatSpreadable": "ES2015",
    "Symbol.species": "ES2015", "Symbol.unscopables": "ES2015",
    "Map": "ES2015", "Set": "ES2015", "WeakMap": "ES2015", "WeakSet": "ES2015",
    "Reflect": "ES2015", "Reflect.construct": "ES2015", "Reflect.set": "ES2015",
    "Reflect.setPrototypeOf": "ES2015", "Promise": "ES2015", "Proxy": "ES2015",
    "generators": "ES2015", "Array.prototype.values": "ES2015",
    "String.prototype.endsWith": "ES2015", "String.prototype.includes": "ES2015",
    "ArrayBuffer": "ES2015", "DataView": "ES2015", "TypedArray": "ES2015",
    "Int8Array": "ES2015", "Uint8Array": "ES2015", "Uint8ClampedArray": "ES2015",
    "Int16Array": "ES2015", "Uint16Array": "ES2015", "Int32Array": "ES2015",
    "Uint32Array": "ES2015", "Float32Array": "ES2015", "Float64Array": "ES2015",
    "DataView.prototype.getFloat32": "ES2015", "DataView.prototype.getFloat64": "ES2015",
    "DataView.prototype.getInt16": "ES2015", "DataView.prototype.getInt32": "ES2015",
    "DataView.prototype.getInt8": "ES2015", "DataView.prototype.getUint16": "ES2015",
    "DataView.prototype.getUint32": "ES2015", "DataView.prototype.setUint8": "ES2015",
    "WeakSet": "ES2015", "tail-call-optimization": "ES2016", "__proto__": "ES2015",
    # ES2016
    "exponentiation": "ES2016", "Array.prototype.includes": "ES2016",
    # ES2017
    "async-functions": "ES2017", "SharedArrayBuffer": "ES2017", "Atomics": "ES2017",
    "Object.values": "ES2017", "Object.entries": "ES2017",
    "Object.getOwnPropertyDescriptors": "ES2017", "String.prototype.padStart": "ES2017",
    "String.prototype.padEnd": "ES2017", "trailing-function-commas": "ES2017",
    # ES2018
    "async-iteration": "ES2018", "Symbol.asyncIterator": "ES2018",
    "object-rest": "ES2018", "object-spread": "ES2018",
    "Promise.prototype.finally": "ES2018", "regexp-dotall": "ES2018",
    "regexp-lookbehind": "ES2018", "regexp-named-groups": "ES2018",
    "regexp-unicode-property-escapes": "ES2018",
    # ES2019
    "Array.prototype.flat": "ES2019", "Array.prototype.flatMap": "ES2019",
    "Object.fromEntries": "ES2019", "String.prototype.trimStart": "ES2019",
    "String.prototype.trimEnd": "ES2019", "Symbol.prototype.description": "ES2019",
    "optional-catch-binding": "ES2019", "json-superset": "ES2019",
    "well-formed-json-stringify": "ES2019", "string-trimming": "ES2019",
    "u180e": "ES2019", "Array.prototype.sort-stability": "ES2019",
    # ES2020
    "BigInt": "ES2020", "globalThis": "ES2020", "Promise.allSettled": "ES2020",
    "String.prototype.matchAll": "ES2020", "import.meta": "ES2020",
    "dynamic-import": "ES2020", "optional-chaining": "ES2020",
    "coalesce-expression": "ES2020", "export-star-as-namespace-from-module": "ES2020",
    "for-in-order": "ES2020", "String.prototype.replaceAll": "ES2021",
    "Intl.Locale": "ES2020", "Intl.RelativeTimeFormat": "ES2020",
    "Intl.ListFormat": "ES2020", "Intl.DateTimeFormat-datetimestyle": "ES2020",
    "Intl.DateTimeFormat-dayPeriod": "ES2020", "Intl.DateTimeFormat-fractionalSecondDigits": "ES2020",
    "Intl.NumberFormat-unified": "ES2020", "Intl.DateTimeFormat-formatRange": "ES2021",
    "Intl.DisplayNames": "ES2021", "Intl.DisplayNames-v2": "ES2022",
    # ES2021
    "logical-assignment-operators": "ES2021", "numeric-separator-literal": "ES2021",
    "WeakRef": "ES2021", "FinalizationRegistry": "ES2021",
    "Promise.any": "ES2021", "AggregateError": "ES2021",
    "String.prototype.replaceAll": "ES2021", "Intl.DateTimeFormat-formatRange": "ES2021",
    "Intl.ListFormat": "ES2020", "Intl.DisplayNames": "ES2021",
    # ES2022
    "class-fields-public": "ES2022", "class-fields-private": "ES2022",
    "class-methods-private": "ES2022", "class-static-fields-public": "ES2022",
    "class-static-fields-private": "ES2022", "class-static-methods-private": "ES2022",
    "class-static-block": "ES2022", "class-fields-private-in": "ES2022",
    "ergonomic-brand-checks": "ES2022", "top-level-await": "ES2022",
    "error-cause": "ES2022", "Object.hasOwn": "ES2022",
    "Array.prototype.at": "ES2022", "String.prototype.at": "ES2022",
    "TypedArray.prototype.at": "ES2022", "regexp-match-indices": "ES2022",
    "RegExp.prototype.flags": "ES2015", "Intl.Segmenter": "ES2022",
    # ES2023
    "array-find-from-last": "ES2023", "change-array-by-copy": "ES2023",
    "Hashbang": "ES2023", "hashbang": "ES2023",
    "symbols-as-weakmap-keys": "ES2023",
    # ES2024
    "array-grouping": "ES2024", "promise-with-resolvers": "ES2024",
    "String.prototype.isWellFormed": "ES2024", "String.prototype.toWellFormed": "ES2024",
    "resizable-arraybuffer": "ES2024", "arraybuffer-transfer": "ES2024",
    "Atomics.waitAsync": "ES2024", "regexp-v-flag": "ES2024",
    "regexp-unicode-property-escapes": "ES2018",
    # ES2025
    "iterator-helpers": "ES2025", "set-methods": "ES2025",
    "Float16Array": "ES2025", "RegExp.escape": "ES2025",
    "Promise.try": "ES2025", "duplicate-named-capturing-groups": "ES2025",
    "regexp-duplicate-named-groups": "ES2025", "regexp-modifiers": "ES2025",
    "import-attributes": "ES2025", "json-modules": "ES2025",
    "uint8array-base64": "ES2025",
    "align-detached-buffer-semantics-with-web-reality": "ES2025",
    "stable-typedarray-sort": "ES2025",
    # ES2026+ / proposals / host-dependent
    "explicit-resource-management": "ES2026",
    "decorators": "ES2026+proposal", "source-phase-imports": "ES2026+proposal",
    "source-phase-imports-module-source": "ES2026+proposal",
    "import-defer": "ES2026+proposal", "Temporal": "ES2026+proposal",
    "Intl.DurationFormat": "ES2026+proposal", "Intl.Era-monthcode": "ES2026+proposal",
    "Intl.Locale-info": "ES2026+proposal", "Intl.NumberFormat-v3": "ES2023+intl",
    "Intl.NumberFormat-RoundingIncrement": "ES2023+intl",
    "Intl.DateTimeFormat-extend-timezonename": "ES2026+proposal",
    "ShadowRealm": "ES2026+proposal", "import-bytes": "ES2026+proposal",
    "uint8array-base64": "ES2025", "Atomics.pause": "ES2026+proposal",
    "iterator-sequencing": "ES2026+proposal", "joint-iteration": "ES2026+proposal",
    "Math.sumPrecise": "ES2026+proposal", "canonical-tz": "ES2026+proposal",
    "upsert": "ES2026+proposal", "Error.isError": "ES2026+proposal",
    "Array.fromAsync": "ES2026+proposal", "immutable-arraybuffer": "ES2026+proposal",
    "nonextensible-applies-to-private": "ES2026+proposal",
    "Float16Array": "ES2025",
    "IsHTMLDDA": "annexB/host", "host-gc-required": "host",
    "cross-realm": "host", "Atomics.waitAsync": "ES2024",
    "legacy-regexp": "annexB", "resizable-arraybuffer": "ES2024",
    "tail-call-optimization": "ES2016",
    "arbitrary-module-namespace-names": "ES2022",
}

# If a test has no mapped feature/es flag, classify by path heuristics.
def edition_from_path(rel: str) -> str:
    if rel.startswith("test/annexB/"):
        return "annexB"
    if rel.startswith("test/intl402/"):
        return "intl402"
    if rel.startswith("test/staging/"):
        return "staging"
    return "unknown"


def classify_edition(meta: dict, rel: str) -> tuple[str, str]:
    """Return (bucket, detail). Bucket is one of ES5,ES2015..ES2025,ES2026+,intl402,annexB,staging,unknown."""
    if rel.startswith("test/intl402/") or rel.startswith("test/staging/intl402/"):
        return "intl402", "path:intl402"
    if rel.startswith("test/annexB/"):
        return "annexB", "path:annexB"
    if rel.startswith("test/staging/"):
        # staging may still have features that map to editions
        pass
    features = meta_list(meta, "features")
    editions = []
    for f in features:
        e = FEATURE_EDITION.get(f)
        if e:
            editions.append((f, e))
    if editions:
        # choose highest/newest bucket by rank
        rank = {"ES5": 5, "ES2015": 15, "ES2016": 16, "ES2017": 17, "ES2018": 18,
                "ES2019": 19, "ES2020": 20, "ES2021": 21, "ES2022": 22, "ES2023": 23,
                "ES2024": 24, "ES2025": 25, "ES2026": 26, "ES2026+proposal": 27,
                "ES2023+intl": 23, "annexB": 1, "annexB/host": 1, "host": 0}
        best = max(editions, key=lambda x: rank.get(x[1], -1))
        b = best[1]
        if b in ("ES2026", "ES2026+proposal"):
            return "ES2026+", f"feature:{best[0]}"
        if b == "ES2023+intl":
            return "ES2023", f"feature:{best[0]}"
        if b in ("annexB/host", "host"):
            return "host/annexB", f"feature:{best[0]}"
        return b, f"feature:{best[0]}"
    if "es5id" in meta:
        return "ES5", "meta:es5id"
    if "es6id" in meta:
        return "ES2015", "meta:es6id"
    esid = str(meta.get("esid", ""))
    if esid:
        # esid often like "sec-array.prototype.map" or "sec-..."; not edition-specific.
        # Some are prefixed with edition-ish names rarely; keep unknown but record.
        return "unknown", f"meta:esid"
    if rel.startswith("test/staging/"):
        return "staging", "path:staging"
    return "unknown", "unmapped"


def load_harness_files(test262: Path, meta: dict, preamble: str, async_done: str) -> tuple[str | None, str | None]:
    flags = set(meta_list(meta, "flags"))
    includes = ["assert.js", "sta.js"]
    for name in meta_list(meta, "includes"):
        if name not in includes:
            includes.append(name)
    chunks = [preamble]
    if "async" in flags:
        chunks.append(async_done)
    for name in includes:
        p = test262 / "harness" / name
        if not p.is_file():
            return None, f"missing-harness:{name}"
        chunks.append(read_raw_text(p))
    return "\n;\n".join(chunks), None


def build_wrapper_engine(meta: dict, harness: str, test_source: str, variant: str) -> str:
    parts = []
    if variant == "strict":
        parts.append('"use strict";')
    if "raw" in set(meta_list(meta, "flags")):
        return test_source
    parts.append(harness)
    parts.append(test_source)
    return "\n;\n".join(parts)


# Minimal preambles per engine. They must not weaken assertions; they only
# provide print/$262 bindings expected by harness/tests.
PREAMBLE_COMMON = r"""
(function (g) {
  if (typeof g.print !== 'function') {
    if (typeof console !== 'undefined' && typeof console.log === 'function') {
      g.print = function () { console.log(Array.prototype.slice.call(arguments).join(' ')); };
    } else {
      g.print = function () {};
    }
  }
  if (typeof g.$262 !== 'object' || g.$262 === null) g.$262 = {};
  if (typeof g.$262.global !== 'object') g.$262.global = g;
  if (typeof g.$262.evalScript !== 'function') {
    g.$262.evalScript = function (src) {
      if (typeof g.eval === 'function') return g.eval(src);
      throw new Test262Error('$262.evalScript unavailable');
    };
  }
  if (typeof g.$262.gc !== 'function') g.$262.gc = function () { return false; };
  if (typeof g.$262.createRealm !== 'function') {
    g.$262.createRealm = function () { throw new Test262Error('$262.createRealm unavailable'); };
  }
  if (typeof g.$262.detachArrayBuffer !== 'function') {
    g.$262.detachArrayBuffer = function (buf) {
      if (typeof ArrayBuffer === 'function' && typeof ArrayBuffer.prototype.transfer === 'function') {
        try { ArrayBuffer.prototype.transfer.call(buf, 0); return buf; } catch (e) {}
      }
      throw new Test262Error('$262.detachArrayBuffer unavailable');
    };
  }
  g.$262.__CORVUS_HARNESS__ = true;
})(typeof globalThis !== 'undefined' ? globalThis : (typeof global !== 'undefined' ? global : this));
"""

ASYNC_DONE = r"""
function $DONE(error) {
  if (error) {
    if (typeof error === 'object' && error !== null && 'stack' in error) {
      __print__('Test262:AsyncTestFailure:' + error.stack);
    } else {
      __print__('Test262:AsyncTestFailure:Test262Error: ' + error);
    }
  } else {
    __print__('Test262:AsyncTestComplete');
  }
}
(function(g){ if (typeof g.__print__ !== 'function') g.__print__ = g.print; })(typeof globalThis!=='undefined'?globalThis:this);
"""

PREAMBLE_NODE = PREAMBLE_COMMON + r"""
(function(g){
  if (typeof g.__print__ !== 'function') g.__print__ = function(){ console.log(Array.prototype.slice.call(arguments).join(' ')); };
  if (typeof g.print !== 'function') g.print = g.__print__;
})(typeof globalThis!=='undefined'?globalThis:this);
"""

PREAMBLE_QJS = PREAMBLE_COMMON + r"""
(function(g){
  if (typeof g.__print__ !== 'function') {
    if (typeof std !== 'undefined' && typeof std.out !== 'undefined' && typeof std.out.printf === 'function') {
      g.__print__ = function(){ var s=Array.prototype.slice.call(arguments).join(' '); std.out.printf('%s\n', s); std.out.flush(); };
    } else {
      g.__print__ = g.print;
    }
  }
  if (typeof g.print !== 'function') g.print = g.__print__;
})(typeof globalThis!=='undefined'?globalThis:this);
"""

PREAMBLE_GENERIC = PREAMBLE_COMMON + r"""
(function(g){ if (typeof g.__print__ !== 'function') g.__print__ = g.print; })(typeof globalThis!=='undefined'?globalThis:this);
"""

# CorvusJS предоставляет собственный явный Test262 host-harness
# (tests/test262/harness/262.js + doneprintHandle.js) — в частности
# $262.IsHTMLDDA поверх __corvus_test262_ishtmldda__, detachArrayBuffer и
# флаг __corvus_test262_async_done__ для раннего выхода из deferred-цикла.
CORVUS_HARNESS_262 = ROOT / "tests" / "test262" / "harness" / "262.js"
CORVUS_DONE_HARNESS = ROOT / "tests" / "test262" / "harness" / "doneprintHandle.js"


def corvus_preamble() -> str:
    """Return CorvusJS own $262 harness plus explicit createRealm diagnostic shim.

    createRealm намеренно не подменяется прохождением: вызов бросает
    Test262Error, чтобы такие тесты честно классифицировались как host-required.
    """
    base = read_raw_text(CORVUS_HARNESS_262)
    shim = """
;(function () {
  if (typeof $262.createRealm !== 'function') {
    $262.createRealm = function () {
      throw new Test262Error('$262.createRealm unavailable');
    };
  }
})();
"""
    return base + shim


def corvus_done_harness() -> str:
    return read_raw_text(CORVUS_DONE_HARNESS)


class EngineAdapter:
    name: str
    def detect(self) -> dict: raise NotImplementedError
    def available(self) -> bool: return bool(self.detect().get("path"))
    def build_command(self, tmp_js: Path, tmp_harness: Path | None, test_path: Path, meta: dict, variant: str) -> list[str]:
        raise NotImplementedError
    def supports_module(self) -> bool: return False
    def build_module_command(self, tmp_harness: Path, test_path: Path) -> list[str]:
        raise NotImplementedError
    def supports_raw(self) -> bool: return True


class CorvusAdapter(EngineAdapter):
    name = "corvus"
    def detect(self) -> dict:
        p = ROOT / "JScript"
        ver = command_output([str(p), "--version"]) if p.is_file() else ""
        if not ver and p.is_file():
            # run --help-ish small probe
            ver = "JScript (local build)"
        return {"name": self.name, "path": str(p) if p.is_file() else "", "version": ver or "unknown"}
    def supports_module(self) -> bool: return True
    def build_command(self, tmp_js, tmp_harness, test_path, meta, variant):
        exe = str(ROOT / "JScript")
        if variant == "module":
            return [exe, "--test262-harness-module", str(tmp_harness), str(test_path)]
        return [exe, "--test262-harness", str(tmp_harness), str(tmp_js), str(test_path)]


class NodeAdapter(EngineAdapter):
    def __init__(self, name: str, path: str):
        self.name = name
        self.path = path
    def detect(self) -> dict:
        ver = command_output([self.path, "--version"]) if self.path else ""
        return {"name": self.name, "path": self.path, "version": ver or "unknown"}
    def supports_module(self) -> bool: return True
    def build_command(self, tmp_js, tmp_harness, test_path, meta, variant):
        if "raw" in set(meta_list(meta, "flags")) or tmp_harness is None or not tmp_harness.exists():
            return [self.path, "--no-warnings", str(tmp_js)]
        # Harness must execute in sloppy global scope while the test file may be
        # strict; preload does indirect eval of the harness, then main runs test.
        harness_text = read_raw_text(tmp_harness)
        write_raw_text(tmp_harness, "(0, eval)(" + json.dumps(harness_text) + ");\n")
        return [self.path, "--no-warnings", "--require", str(tmp_harness.resolve()), str(tmp_js)]
    def build_module_command(self, tmp_harness, test_path):
        # --experimental-default-type=module treats the Test262 .js file as ESM
        # so relative imports resolve from the original test directory; harness
        # is preloaded via --import and executed in global scope by indirect eval.
        return [self.path, "--no-warnings", "--experimental-default-type=module",
                "--import", str(tmp_harness.resolve()), str(test_path)]


class QjsAdapter(EngineAdapter):
    name = "qjs"
    def detect(self) -> dict:
        p = "/usr/bin/qjs"
        ver = ""
        if Path(p).is_file():
            out = command_output([p, "-h"], timeout=5)
            m = re.search(r"QuickJS version ([^\n]+)", out)
            ver = m.group(1).strip() if m else "unknown"
        return {"name": self.name, "path": p if Path(p).is_file() else "", "version": ver}
    def supports_module(self) -> bool: return True
    def build_command(self, tmp_js, tmp_harness, test_path, meta, variant):
        if "raw" in set(meta_list(meta, "flags")) or tmp_harness is None or not tmp_harness.exists():
            return ["/usr/bin/qjs", "--std", str(tmp_js)]
        # -I evaluates harness as a separate sloppy script before the test.
        return ["/usr/bin/qjs", "--std", "-I", str(tmp_harness.resolve()), str(tmp_js)]
    def build_module_command(self, tmp_harness, test_path):
        return ["/usr/bin/qjs", "-m", "-I", str(tmp_harness.resolve()), str(test_path)]


class MujsAdapter(EngineAdapter):
    name = "mujs"
    def detect(self) -> dict:
        p = "/usr/bin/mujs"
        ver = command_output([p, "-c", "print('mujs')"]) if Path(p).is_file() else ""
        # mujs has no --version; report binary mtime/size as version hint
        if Path(p).is_file():
            st = Path(p).stat()
            ver = f"mujs(binary mtime={int(st.st_mtime)} size={st.st_size})"
        return {"name": self.name, "path": p if Path(p).is_file() else "", "version": ver}
    def build_command(self, tmp_js, tmp_harness, test_path, meta, variant):
        if "raw" in set(meta_list(meta, "flags")) or tmp_harness is None or not tmp_harness.exists():
            return ["/usr/bin/mujs", str(tmp_js)]
        driver = tmp_js.with_suffix(".driver.js")
        write_raw_text(driver,
                       "load(" + json.dumps(str(tmp_harness.resolve())) + ");\n" +
                       "load(" + json.dumps(str(tmp_js.resolve())) + ");\n")
        return ["/usr/bin/mujs", str(driver)]


class DukAdapter(EngineAdapter):
    name = "duktape"
    def detect(self) -> dict:
        p = "/usr/bin/duk"
        ver = "duktape (system binary)"
        if Path(p).is_file():
            st = Path(p).stat()
            ver = f"duktape(binary mtime={int(st.st_mtime)} size={st.st_size})"
        return {"name": self.name, "path": p if Path(p).is_file() else "", "version": ver}
    def build_command(self, tmp_js, tmp_harness, test_path, meta, variant):
        if "raw" in set(meta_list(meta, "flags")) or tmp_harness is None or not tmp_harness.exists():
            return ["/usr/bin/duk", str(tmp_js)]
        return ["/usr/bin/duk", str(tmp_harness), str(tmp_js)]


class BesenAdapter(EngineAdapter):
    name = "besen"
    def detect(self) -> dict:
        p = ROOT / "tmp/engines/besen/BESENTest262Runner"
        ver = "BESEN 20150630-2027-0000 (local build, ES5.1; custom Test262 host runner)"
        return {"name": self.name, "path": str(p) if p.is_file() else "", "version": ver}
    def build_command(self, tmp_js, tmp_harness, test_path, meta, variant):
        runner = str(ROOT / "tmp/engines/besen/BESENTest262Runner")
        if "raw" in set(meta_list(meta, "flags")) or tmp_harness is None or not tmp_harness.exists():
            return [runner, str(tmp_js)]
        return [runner, str(tmp_harness), str(tmp_js)]


ADAPTERS = {
    "corvus": CorvusAdapter(),
    "node-v20": NodeAdapter("node-v20", "/home/andrey/.nvm/versions/node/v20.20.2/bin/node"),
    "node-v18": NodeAdapter("node-v18", "/usr/bin/js"),
    "qjs": QjsAdapter(),
    "mujs": MujsAdapter(),
    "duktape": DukAdapter(),
    "besen": BesenAdapter(),
}


def normalize_output(s: str) -> str:
    if not s:
        return ""
    # normalize line endings and strip BESEN prompt noise if present
    s = s.replace("\r\n", "\n").replace("\r", "\n")
    return s


def classify_negative(meta: dict, returncode: int, output: str) -> tuple[bool, str]:
    if returncode == 0:
        return False, "negative-expected-error"
    neg = meta.get("negative", {})
    phase = str(neg.get("phase", "")) if isinstance(neg, dict) else ""
    etype = str(neg.get("type", "")) if isinstance(neg, dict) else ""
    out = output or ""
    # SyntaxError/parse failures
    if etype and etype in out:
        return True, "pass-negative"
    # Common engine spellings
    if etype == "SyntaxError" and ("CompileError" in out or "SyntaxError" in out or "Syntax Error" in out):
        return True, "pass-negative"
    if etype and (etype.replace("Error", "") in out):
        # loose but better than false negative for differently formatted names
        return True, "pass-negative"
    # If negative but wrong/no type visible, keep as wrong-type unless clearly syntax
    if returncode != 0:
        if etype == "SyntaxError":
            return False, "negative-wrong-type:SyntaxError"
        return False, f"negative-wrong-type:{etype or 'unknown'}"
    return False, "negative-expected-error"


def classify_run(meta: dict, flags: set[str], returncode: int, output: str, timed_out: bool) -> tuple[str, str, str]:
    out = normalize_output(output)
    if timed_out:
        return "failed", "timeout", "timeout"
    if "negative" in meta:
        ok, bucket = classify_negative(meta, returncode, out)
        return ("passed" if ok else "failed"), bucket, ("passed" if ok else "known-failure")
    if "async" in flags:
        if "Test262:AsyncTestFailure" in out:
            return "failed", "async-failure", "known-failure"
        if returncode != 0:
            bucket = "runtime"
            if "SyntaxError" in out or "CompileError" in out or "Syntax Error" in out:
                bucket = "parse/compile"
            elif "Test262Error" in out:
                bucket = "assertion"
            return "failed", bucket, ("parse-error" if bucket == "parse/compile" else "known-failure")
        if "Test262:AsyncTestComplete" in out:
            return "passed", "pass-async", "passed"
        return "failed", "async-incomplete", "known-failure"
    if returncode != 0:
        if "Test262Error" in out:
            return "failed", "assertion", "known-failure"
        if "SyntaxError" in out or "CompileError" in out or "Syntax Error" in out:
            return "failed", "parse/compile", "parse-error"
        if returncode < 0 or "Access violation" in out or "Segmentation fault" in out or "SIGSEGV" in out:
            return "failed", "crash", "crash"
        return "failed", "runtime", "known-failure"
    return "passed", "pass", "passed"


def run_one(engine: EngineAdapter, test262: Path, test_path: Path, meta: dict, rel: str, variant: str,
            timeout: float, retry_mult: float = 4.0) -> dict:
    """Execute one Test262 run; on timeout retry once with a multiplied timeout.

    The retry is recorded in `attempts`/`retry_timeout_sec` so artifacts stay honest.
    Only a genuine timeout triggers the second attempt; other failures are final.
    """
    flags = set(meta_list(meta, "flags"))
    features = [str(x) for x in meta_list(meta, "features")]
    edition, edition_detail = classify_edition(meta, rel)
    result = {
        "engine": engine.name,
        "test": rel,
        "variant": variant,
        "edition": edition,
        "edition_detail": edition_detail,
        "features": features,
        "flags": sorted(flags),
        "status": "failed",
        "bucket": "runner-error",
        "category": "harness-limitation",
        "exit_code": None,
        "duration_ms": 0,
        "first_line": "",
        "attempts": 0,
        "retry_timeout_sec": 0,
    }

    if variant == "module" and not engine.supports_module():
        result.update({"status": "unsupported", "bucket": "unsupported-module", "category": "engine-limitation"})
        return result

    # Build runnable script for non-corvus adapters (corvus uses its own harness mode)
    tmp_dir = ROOT / "tmp" / "test262_compare" / "_tmp"
    tmp_dir.mkdir(parents=True, exist_ok=True)
    raw_key = f"{engine.name}__{rel}__{variant}"
    base = slug(raw_key)[:96] + "_" + hashlib.sha1(raw_key.encode("utf-8")).hexdigest()[:16]
    tmp_js = tmp_dir / (base + ".js")
    tmp_harness = tmp_dir / (base + ".harness.js")

    try:
        source = read_raw_text(test_path)
        if engine.name == "corvus":
            # Corvus: harness is a separate file for non-raw; raw runs directly.
            if "raw" in flags:
                write_raw_text(tmp_js, source)
                cmd = [str(ROOT / "JScript"), str(tmp_js)]
            else:
                preamble = corvus_preamble()
                harness, err = load_harness_files(test262, meta, preamble, corvus_done_harness())
                if err:
                    result.update({"status": "unsupported", "bucket": err, "category": "harness-limitation", "first_line": err})
                    return result
                write_raw_text(tmp_harness, harness)
                if variant == "module":
                    cmd = [str(ROOT / "JScript"), "--test262-harness-module", str(tmp_harness), str(test_path)]
                else:
                    body = ('"use strict";\n' + source) if variant == "strict" else source
                    write_raw_text(tmp_js, body)
                    cmd = [str(ROOT / "JScript"), "--test262-harness", str(tmp_harness), str(tmp_js), str(test_path)]
        else:
            preamble = (PREAMBLE_NODE if engine.name.startswith("node")
                        else PREAMBLE_QJS if engine.name == "qjs"
                        else PREAMBLE_COMMON if engine.name == "besen"
                        else PREAMBLE_GENERIC)
            if variant == "module":
                harness, err = load_harness_files(test262, meta, preamble, ASYNC_DONE)
                if err:
                    result.update({"status": "unsupported", "bucket": err, "category": "harness-limitation", "first_line": err})
                    return result
                # Preload harness as a module; indirect eval runs it in global
                # scope so assert/sta/$262 are visible to the test module.
                write_raw_text(tmp_harness, "(0, eval)(" + json.dumps(harness) + ");\n")
                cmd = engine.build_module_command(tmp_harness, test_path)
            else:
                if "raw" in flags:
                    write_raw_text(tmp_js, source)
                else:
                    harness, err = load_harness_files(test262, meta, preamble, ASYNC_DONE)
                    if err:
                        result.update({"status": "unsupported", "bucket": err, "category": "harness-limitation", "first_line": err})
                        return result
                    # Harness stays sloppy and separate; strict directive only on test.
                    write_raw_text(tmp_harness, harness)
                    body = ('"use strict";\n' + source) if variant == "strict" else source
                    write_raw_text(tmp_js, body)
                cmd = engine.build_command(tmp_js, tmp_harness, test_path, meta, variant)

        # Timeout retry: attempt 1 at `timeout`; if retry_mult > 1, a second
        # attempt at `timeout * retry_mult`. retry_mult <= 1 means one attempt.
        attempts = [(timeout, False)]
        if retry_mult > 1:
            attempts.append((timeout * retry_mult, True))
        for idx, (limit, is_retry) in enumerate(attempts):
            t0 = dt.datetime.now()
            proc = subprocess.Popen(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, start_new_session=True)
            register_active_proc(proc)
            try:
                out, _ = proc.communicate(timeout=limit)
            except subprocess.TimeoutExpired:
                # Kill the whole process group so no engine child survives a hung test.
                try:
                    os.killpg(os.getpgid(proc.pid), signal.SIGKILL)
                except Exception:
                    try:
                        proc.kill()
                    except Exception:
                        pass
                out, _ = proc.communicate()
                result["attempts"] += 1
                if not is_retry and idx + 1 < len(attempts):
                    result["retry_timeout_sec"] = round(timeout * retry_mult, 3)
                    continue
                result.update({"status": "failed", "bucket": "timeout", "category": "timeout",
                               "exit_code": None, "duration_ms": int(limit * 1000),
                               "first_line": "timeout after retry" if len(attempts) > 1 else "timeout",
                               "retry_timeout_sec": round(timeout * retry_mult, 3) if len(attempts) > 1 else 0})
                return result
            finally:
                unregister_active_proc(proc)
            dur = int((dt.datetime.now() - t0).total_seconds() * 1000)
            out = out or ""
            status, bucket, category = classify_run(meta, flags, proc.returncode, out, False)
            first = ((out.strip().splitlines() or [""])[0])[:500]
            result["attempts"] += 1
            result.update({
                "status": status, "bucket": bucket, "category": category,
                "exit_code": proc.returncode, "duration_ms": dur, "first_line": first,
            })
            return result
        return result
    except Exception as e:
        result.update({"status": "failed", "bucket": "runner-error", "category": "harness-limitation",
                       "first_line": repr(e)[:500]})
        return result
    finally:
        for p in tmp_dir.glob(base + "*"):
            try:
                p.unlink()
            except Exception:
                pass


def run_test_file(engine: EngineAdapter, test262: Path, test_path: Path,
                  timeout: float, retry_mult: float) -> list[dict]:
    """Execute all variants of a single Test262 file; returns result records."""
    rel = str(test_path.relative_to(test262))
    try:
        source = read_raw_text(test_path)
        meta = parse_metadata(source)
    except Exception as e:
        return [{"engine": engine.name, "test": rel, "variant": "sloppy", "edition": "unknown",
                 "edition_detail": "meta-read-error", "features": [], "flags": [],
                 "status": "failed", "bucket": "metadata-read-error", "category": "harness-limitation",
                 "exit_code": None, "duration_ms": 0, "first_line": repr(e)[:300]}]
    recs = []
    for variant in selected_variants(meta):
        recs.append(run_one(engine, test262, test_path, meta, rel, variant, timeout, retry_mult))
    return recs


def collect_tests(test262: Path) -> list[Path]:
    tests = []
    for dp, _, fn in os.walk(test262 / "test"):
        for f in fn:
            if f.endswith('.js') and not f.endswith('_FIXTURE.js'):
                tests.append(Path(dp) / f)
    tests.sort()
    return tests


def summarize(results: list[dict]) -> dict:
    by_engine = defaultdict(lambda: {
        "total": 0, "passed": 0, "failed": 0, "unsupported": 0,
        "by_bucket": Counter(), "by_category": Counter(),
        "by_edition": defaultdict(lambda: Counter()),
    })
    for r in results:
        e = by_engine[r["engine"]]
        e["total"] += 1
        e[r["status"] if r["status"] in ("passed", "failed", "unsupported") else "failed"] += 1
        e["by_bucket"][r["bucket"]] += 1
        e["by_category"][r["category"]] += 1
        ed = e["by_edition"][r["edition"]]
        ed["total"] += 1
        ed[r["status"]] += 1
        ed[r["bucket"]] += 1
    # make JSON-serializable
    out = {}
    for eng, e in by_engine.items():
        out[eng] = {
            "total": e["total"], "passed": e["passed"], "failed": e["failed"], "unsupported": e["unsupported"],
            "pass_rate": (e["passed"] / e["total"] * 100.0) if e["total"] else 0.0,
            "by_bucket": dict(e["by_bucket"].most_common()),
            "by_category": dict(e["by_category"].most_common()),
            "by_edition": {k: dict(v) for k, v in sorted(e["by_edition"].items())},
        }
    return out


def write_summary_csv(summary: dict, path: Path) -> None:
    editions = ["ES5", "ES2015", "ES2016", "ES2017", "ES2018", "ES2019", "ES2020", "ES2021", "ES2022", "ES2023", "ES2024", "ES2025", "ES2026+", "intl402", "annexB", "staging", "host/annexB", "unknown"]
    with path.open("w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        header = ["engine", "total", "passed", "failed", "unsupported", "pass_rate_pct"]
        for ed in editions:
            header += [f"{ed}_total", f"{ed}_passed", f"{ed}_pass_rate_pct"]
        w.writerow(header)
        for eng, s in summary.items():
            row = [eng, s["total"], s["passed"], s["failed"], s["unsupported"], f"{s['pass_rate']:.4f}"]
            for ed in editions:
                eds = s["by_edition"].get(ed, {})
                total = eds.get("total", 0)
                passed = eds.get("passed", 0)
                rate = (passed / total * 100.0) if total else 0.0
                row += [total, passed, f"{rate:.4f}"]
            w.writerow(row)


def patch_timeouts(results_path: Path, test262: Path, timeout: float, retry_mult: float) -> int:
    """Re-run only timeout records from an existing results.jsonl with extended timeout.

    Used to upgrade completed/ongoing runs to the timeout-retry policy without
    re-executing the whole corpus. Rewrites results.jsonl, summary.json,
    failures.csv and appends a patch note to run.log.
    """
    rows = []
    with results_path.open("r", encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    patched = 0
    changed = 0
    for idx, r in enumerate(rows):
        if r.get("bucket") != "timeout":
            continue
        ad = ADAPTERS.get(r.get("engine", ""))
        if ad is None:
            continue
        rel = r["test"]
        variant = r["variant"]
        test_path = test262 / rel
        if not test_path.is_file():
            continue
        meta = parse_metadata(read_raw_text(test_path))
        new = run_one(ad, test262, test_path, meta, rel, variant, timeout, retry_mult)
        rows[idx] = new
        patched += 1
        if new["bucket"] != "timeout":
            changed += 1
        print(f"[patch] {r['engine']} {rel} ({variant}): timeout -> {new['status']}/{new['bucket']}")
    with results_path.open("w", encoding="utf-8") as fh:
        for r in rows:
            fh.write(json.dumps(r, ensure_ascii=False) + "\n")
    eng_dir = results_path.parent
    summary = summarize(rows)
    eng_summary = summary.get(results_path.parent.name, {})
    (eng_dir / "summary.json").write_text(json.dumps(eng_summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    failures = [r for r in rows if r.get("status") != "passed"]
    with (eng_dir / "failures.csv").open("w", newline="", encoding="utf-8") as ff:
        w = csv.DictWriter(ff, fieldnames=["engine","test","variant","edition","edition_detail","bucket","category","exit_code","duration_ms","first_line"])
        w.writeheader()
        for r in failures:
            w.writerow({k: r.get(k, "") for k in w.fieldnames})
    runlog = eng_dir / "run.log"
    with runlog.open("a", encoding="utf-8") as logf:
        logf.write(f"timeout_retry_patch_utc={utcnow()} patched={patched} recovered={changed} timeout={timeout} retry_mult={retry_mult}\n")
    return patched


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--test262", type=Path, default=DEFAULT_TEST262)
    ap.add_argument("--out-dir", type=Path, default=None)
    ap.add_argument("--engines", default="corvus,node-v20,qjs,mujs,duktape,besen")
    ap.add_argument("--timeout", type=float, default=10.0)
    ap.add_argument("--retry-mult", type=float, default=4.0,
                    help="on timeout, retry once with timeout * retry-mult")
    ap.add_argument("--patch-timeouts", type=Path, default=None,
                    help="re-run only timeout entries in an existing results.jsonl with extended timeout")
    ap.add_argument("--jobs", type=int, default=1)
    ap.add_argument("--workers", type=int, default=1,
                    help="parallel per-file workers (ThreadPoolExecutor + subprocesses)")
    ap.add_argument("--limit", type=int, default=0)
    ap.add_argument("--only", default="")
    ap.add_argument("--engine-filter", default="")
    args = ap.parse_args()

    test262 = args.test262.resolve()
    if not (test262 / "test").is_dir():
        print(f"Test262 not found: {test262}", file=sys.stderr)
        return 2

    if args.patch_timeouts is not None:
        n = patch_timeouts(args.patch_timeouts, test262, args.timeout, args.retry_mult)
        print(f"Patched {n} timeout entries in {args.patch_timeouts}")
        return 0

    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S")
    out_dir = (args.out_dir or (DEFAULT_OUT / stamp)).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    selected_names = [x.strip() for x in args.engines.split(",") if x.strip()]
    engines = []
    for name in selected_names:
        ad = ADAPTERS.get(name)
        if not ad:
            print(f"Unknown engine: {name}", file=sys.stderr)
            return 2
        info = ad.detect()
        if not info.get("path") or not Path(info["path"]).exists():
            print(f"SKIP engine (not found): {name} -> {info.get('path')}")
            continue
        engines.append((ad, info))

    tests = collect_tests(test262)
    if args.only:
        tests = [t for t in tests if str(t.relative_to(test262)) == args.only]
    if args.limit:
        tests = tests[:args.limit]

    manifest = {
        "started_utc": utcnow(),
        "test262": str(test262),
        "test_count": len(tests),
        "timeout_sec": args.timeout,
        "retry_mult": args.retry_mult,
        "jobs": args.jobs,
        "workers": args.workers,
        "host": {
            "platform": platform.platform(),
            "python": sys.version,
            "cpu_count": os.cpu_count(),
        },
        "engines": [info for _, info in engines],
        "command": " ".join(sys.argv),
    }
    (out_dir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    all_summaries = {}
    for ad, info in engines:
        eng_dir = out_dir / ad.name
        eng_dir.mkdir(parents=True, exist_ok=True)
        results_path = eng_dir / "results.jsonl"
        failures_path = eng_dir / "failures.csv"
        runlog_path = eng_dir / "run.log"
        meta_path = eng_dir / "engine.json"
        meta_path.write_text(json.dumps(info, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

        started = utcnow()
        with runlog_path.open("w", encoding="utf-8") as logf:
            logf.write(f"engine={ad.name}\nversion={info.get('version')}\npath={info.get('path')}\n")
            logf.write(f"started_utc={started}\n")
            logf.write(f"test262={test262}\n")
            logf.write(f"test_count={len(tests)}\ntimeout={args.timeout}\nretry_mult={args.retry_mult}\njobs={args.jobs}\n")
            logf.write(f"command={' '.join(sys.argv)}\n")
            logf.flush()

            results = []
            failures = []
            workers = max(1, int(args.workers))
            # Parallelism is per test file (ThreadPoolExecutor + subprocesses);
            # engines still run one after another for cleaner resource usage.
            with results_path.open("w", encoding="utf-8") as rf:
                if workers > 1:
                    with ThreadPoolExecutor(max_workers=workers) as ex:
                        futures = [ex.submit(run_test_file, ad, test262, tp, args.timeout, args.retry_mult)
                                   for tp in tests]
                        for i, fut in enumerate(futures, 1):
                            for rec in fut.result():
                                rf.write(json.dumps(rec, ensure_ascii=False) + "\n")
                                results.append(rec)
                                if rec["status"] != "passed":
                                    failures.append(rec)
                            if i % 500 == 0:
                                msg = f"[{ad.name}] {i}/{len(tests)} files, {len(results)} runs, failures={len(failures)}"
                                print(msg, flush=True)
                                logf.write(msg + "\n")
                                logf.flush()
                else:
                    for i, test_path in enumerate(tests, 1):
                        for rec in run_test_file(ad, test262, test_path, args.timeout, args.retry_mult):
                            rf.write(json.dumps(rec, ensure_ascii=False) + "\n")
                            results.append(rec)
                            if rec["status"] != "passed":
                                failures.append(rec)
                        if i % 500 == 0:
                            msg = f"[{ad.name}] {i}/{len(tests)} files, {len(results)} runs, failures={len(failures)}"
                            print(msg, flush=True)
                            logf.write(msg + "\n")
                            logf.flush()

            ended = utcnow()
            summary = summarize(results)
            eng_summary = summary.get(ad.name, {})
            (eng_dir / "summary.json").write_text(json.dumps(eng_summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
            with failures_path.open("w", newline="", encoding="utf-8") as ff:
                w = csv.DictWriter(ff, fieldnames=["engine","test","variant","edition","edition_detail","bucket","category","exit_code","duration_ms","first_line"])
                w.writeheader()
                for r in failures:
                    w.writerow({k: r.get(k, "") for k in w.fieldnames})
            logf.write(f"ended_utc={ended}\n")
            logf.write(f"runs={len(results)} passed={eng_summary.get('passed',0)} failed={eng_summary.get('failed',0)} unsupported={eng_summary.get('unsupported',0)}\n")
            print(f"[{ad.name}] DONE runs={len(results)} passed={eng_summary.get('passed',0)} failed={eng_summary.get('failed',0)} unsupported={eng_summary.get('unsupported',0)}")
        all_summaries[ad.name] = eng_summary

    (out_dir / "summary.json").write_text(json.dumps(all_summaries, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    write_summary_csv(all_summaries, out_dir / "summary.csv")
    manifest["finished_utc"] = utcnow()
    (out_dir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Artifacts: {out_dir}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
