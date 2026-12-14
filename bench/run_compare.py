#!/usr/bin/env python3
"""Запускает ES5 benchmark на нескольких JS-движках и печатает median-ы.

Каждый процесс выполняет best-of-3 внутри benchmark-файла; runner запускает процесс
--runs раз и берёт median по запускам. Это уменьшает влияние прогрева и
планировщика, но не превращает сравнение с JIT-движками в строгий benchmark.
"""

import argparse
import os
import shutil
import statistics
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_BENCH = ROOT / "bench" / "bench.js"

DEFAULT_ENGINES = [
    ("JScript", [ROOT / "JScript"]),
    ("QuickJS", [shutil.which("qjs"), shutil.which("quickjs")]),
    ("Duktape", [shutil.which("duk"), shutil.which("duktape")]),
    ("MuJS", [shutil.which("mujs")]),
    ("BESEN", [
        shutil.which("besen"),
        shutil.which("BESENShellLinuxAMD64"),
        ROOT / "tmp" / "engines" / "besen" / "build" / "BESENShell",
        ROOT / "tmp" / "engines" / "besen" / "shell" / "BESENShellLinuxAMD64",
    ]),
    ("JerryScript", [shutil.which("jerry"), shutil.which("jerryscript")]),
    ("Node.js (V8)", [shutil.which("node")]),
    ("V8 d8", [shutil.which("d8")]),
]


def engine_name(path):
    base = Path(path).name.lower()
    names = {
        "jscript": "JScript",
        "qjs": "QuickJS",
        "quickjs": "QuickJS",
        "duk": "Duktape",
        "duktape": "Duktape",
        "mujs": "MuJS",
        "besen": "BESEN",
        "besenshelllinuxamd64": "BESEN",
        "besenshelllinux386": "BESEN",
        "jerry": "JerryScript",
        "jerryscript": "JerryScript",
        "node": "Node.js (V8)",
        "nodejs": "Node.js (V8)",
        "d8": "V8 d8",
    }
    return names.get(base, Path(path).name)


def resolve_explicit(spec):
    name = None
    path = spec
    if "=" in spec:
        name, path = spec.split("=", 1)
    found = shutil.which(path)
    if found is not None:
        path = found
    else:
        candidate = Path(path)
        if not candidate.is_absolute():
            candidate = (Path.cwd() / candidate).resolve()
        path = str(candidate)
    if not os.path.isfile(path) or not os.access(path, os.X_OK):
        raise SystemExit("engine is not executable: %s" % spec)
    return (name or engine_name(path), path)


def discover_engines():
    result = []
    for name, candidates in DEFAULT_ENGINES:
        for candidate in candidates:
            if candidate is None:
                continue
            path = str(candidate)
            if os.path.isfile(path) and os.access(path, os.X_OK):
                result.append((name, path))
                break
    if not result:
        raise SystemExit(
            "no JS engines found; install qjs/duk/mujs/besen/jerry/node or pass --engine"
        )
    return result


def parse_benchmarks(stdout):
    values = {}
    for line in stdout.splitlines():
        if not line.startswith("BENCH "):
            continue
        parts = line.split()
        if len(parts) != 3:
            raise ValueError("bad benchmark line: %s" % line)
        name = parts[1]
        values[name] = float(parts[2])
    return values


def run_engine(name, path, runs, timeout, bench_arg):
    samples = {}
    for run in range(runs):
        try:
            proc = subprocess.run(
                [path, bench_arg],
                cwd=str(ROOT),
                text=True,
                capture_output=True,
                timeout=timeout,
            )
        except subprocess.TimeoutExpired:
            raise RuntimeError("timed out after %ss (run %d/%d)" %
                               (timeout, run + 1, runs))
        if proc.returncode != 0:
            detail = proc.stderr.strip() or proc.stdout.strip()
            raise RuntimeError("exit %d (run %d/%d): %s" %
                               (proc.returncode, run + 1, runs, detail))
        try:
            values = parse_benchmarks(proc.stdout)
        except ValueError as exc:
            raise RuntimeError(str(exc))
        if not values:
            raise RuntimeError("no BENCH lines in output")
        for bench, value in values.items():
            samples.setdefault(bench, []).append(value)

    medians = {}
    for bench, values in samples.items():
        medians[bench] = statistics.median(values)
    return medians


def print_table(results):
    names = []
    for _, values in results:
        for bench in values:
            if bench not in names:
                names.append(bench)

    print("| Engine | " + " | ".join(names) + " |")
    print("|---|" + "---:|" * len(names))
    for engine, values in results:
        cells = []
        for bench in names:
            value = values.get(bench)
            cells.append("-" if value is None else "%.1f" % value)
        print("| %s | %s |" % (engine, " | ".join(cells)))
    print()
    print("ops/sec, higher is better; best-of-3 per process, median across runs.")


def main():
    parser = argparse.ArgumentParser(
        description="Compare an ES5 benchmark across installed JS engines."
    )
    parser.add_argument("--benchmark", type=Path, default=DEFAULT_BENCH,
                        help="benchmark file (default: bench/bench.js)")
    parser.add_argument("--runs", type=int, default=3,
                        help="process runs per engine (default: 3)")
    parser.add_argument("--timeout", type=int, default=180,
                        help="timeout per process in seconds (default: 180)")
    parser.add_argument("--engine", action="append", default=[],
                        metavar="[NAME=]PATH",
                        help="explicit engine; repeat for several engines")
    parser.add_argument("--verbose", action="store_true",
                        help="print benchmark command and engine paths")
    args = parser.parse_args()

    if args.runs < 1:
        parser.error("--runs must be >= 1")
    if args.timeout < 1:
        parser.error("--timeout must be >= 1")
    benchmark = args.benchmark.resolve()
    if not benchmark.is_file():
        parser.error("missing %s" % benchmark)
    bench_arg = os.path.relpath(benchmark, ROOT)

    if args.engine:
        engines = [resolve_explicit(spec) for spec in args.engine]
    else:
        engines = discover_engines()

    if args.verbose:
        print("# command: python3 bench/run_compare.py --benchmark %s --runs %d" %
              (os.path.relpath(benchmark, ROOT), args.runs))
        print("# benchmark: %s" % benchmark)
        for name, path in engines:
            print("# engine: %s = %s" % (name, path))
        print()

    results = []
    failed = False
    for name, path in engines:
        try:
            values = run_engine(name, path, args.runs, args.timeout, bench_arg)
        except RuntimeError as exc:
            print("FAIL %s (%s): %s" % (name, path, exc), file=sys.stderr)
            failed = True
            continue
        results.append((name, values))

    if not results:
        return 1
    print_table(results)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
