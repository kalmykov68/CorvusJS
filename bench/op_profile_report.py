#!/usr/bin/env python3
"""Summarize JS_OP_PROFILE output from tmp/profile/bin/JScript-opprof."""
from __future__ import annotations

import argparse
from collections import Counter
from pathlib import Path


def load(path: Path) -> tuple[int, Counter[str], Counter[tuple[str, str]]]:
    total = 0
    ops: Counter[str] = Counter()
    pairs: Counter[tuple[str, str]] = Counter()
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        parts = line.split()
        if not parts:
            continue
        if parts[0] == "OPPROF_TOTAL" and len(parts) >= 2:
            total = int(parts[1])
        elif parts[0] == "OPPROF_OP" and len(parts) >= 3:
            ops[parts[1]] += int(parts[2])
        elif parts[0] == "OPPROF_PAIR" and len(parts) >= 4:
            pairs[(parts[1], parts[2])] += int(parts[3])
    return total, ops, pairs


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("profile", type=Path)
    ap.add_argument("--top", type=int, default=30)
    args = ap.parse_args()

    total, ops, pairs = load(args.profile)
    if total <= 0:
        print("empty profile")
        return 1

    print(f"total instructions: {total}")
    print("\nopcodes:")
    for name, count in ops.most_common(args.top):
        print(f"{count:12d} {count * 100.0 / total:6.2f}%  {name}")

    print("\npairs (fallthrough only):")
    pair_total = sum(pairs.values())
    for pair, count in pairs.most_common(args.top):
        pct = count * 100.0 / pair_total if pair_total else 0.0
        print(f"{count:12d} {pct:6.2f}%  {pair[0]} + {pair[1]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
