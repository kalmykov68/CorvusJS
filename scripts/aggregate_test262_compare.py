#!/usr/bin/env python3
"""Aggregate Test262 compare artifacts into a markdown/JSON summary.

Reads per-engine results.jsonl produced by scripts/run_test262_compare.py.
Only uses real recorded results.
"""
from __future__ import annotations
import argparse, json, csv, os
from collections import Counter, defaultdict
from pathlib import Path

EDITIONS = ["ES5","ES2015","ES2016","ES2017","ES2018","ES2019","ES2020","ES2021","ES2022","ES2023","ES2024","ES2025","ES2026+","intl402","annexB","staging","host/annexB","unknown"]

def load(p: Path):
    rows=[]
    with p.open(encoding='utf-8') as f:
        for line in f:
            line=line.strip()
            if line:
                rows.append(json.loads(line))
    return rows

def summarize(rows):
    s={"total":0,"passed":0,"failed":0,"unsupported":0,"by_bucket":Counter(),"by_category":Counter(),"by_edition":{e:Counter() for e in EDITIONS}}
    for r in rows:
        s["total"]+=1
        st=r.get("status","failed")
        if st not in ("passed","failed","unsupported"): st="failed"
        s[st]+=1
        s["by_bucket"][r.get("bucket","")]+=1
        s["by_category"][r.get("category","")]+=1
        ed=r.get("edition","unknown")
        if ed not in s["by_edition"]: s["by_edition"][ed]=Counter()
        d=s["by_edition"][ed]
        d["total"]+=1; d[st]+=1
    return s

def pct(a,b):
    return (a/b*100.0) if b else 0.0

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('run_dir', type=Path)
    ap.add_argument('--out', type=Path, default=None)
    args=ap.parse_args()
    run_dir=args.run_dir
    engines={}
    for eng_dir in sorted(run_dir.iterdir()):
        if not eng_dir.is_dir(): continue
        # layout: run_dir/<engine>/<engine>/results.jsonl or run_dir/<engine>/results.jsonl
        cand=[eng_dir/eng_dir.name/'results.jsonl', eng_dir/'results.jsonl']
        p=next((c for c in cand if c.exists()), None)
        if not p: continue
        rows=load(p)
        engines[eng_dir.name]=summarize(rows)
    out=args.out or (run_dir/'aggregate_summary.json')
    out.write_text(json.dumps(engines,ensure_ascii=False,indent=2)+"\n",encoding='utf-8')
    # markdown
    lines=["# Test262 compare summary","","| Engine | Runs | Passed | Failed | Unsupported | Pass % |","|---|---:|---:|---:|---:|---:|"]
    for eng,s in engines.items():
        lines.append(f"| {eng} | {s['total']} | {s['passed']} | {s['failed']} | {s['unsupported']} | {pct(s['passed'],s['total']):.2f}% |")
    lines += ["","## By edition (passed/total, %)",""]
    header='| Engine | ' + ' | '.join(EDITIONS) + ' |'
    sep='|---|' + '|'.join(['---:']*len(EDITIONS)) + '|'
    lines += [header,sep]
    for eng,s in engines.items():
        cells=[]
        for ed in EDITIONS:
            d=s['by_edition'].get(ed,{})
            t=d.get('total',0); p=d.get('passed',0)
            cells.append(f"{p}/{t} ({pct(p,t):.1f}%)" if t else "-")
        lines.append(f"| {eng} | " + " | ".join(cells) + " |")
    md=run_dir/'aggregate_summary.md'
    md.write_text('\n'.join(lines)+"\n",encoding='utf-8')
    print(f'wrote {out} and {md}')
    for eng,s in engines.items():
        print(f"{eng}: {s['passed']}/{s['total']} passed ({pct(s['passed'],s['total']):.2f}%), unsupported={s['unsupported']}")
if __name__=='__main__': main()
