#!/usr/bin/env python3
"""Дифференциальный фаззинг поддерживаемого подмножества CorvusJS против Node.

Генерирует детерминированные программы по seed, печатает результат через
`print(JSON.stringify(...))` и сравнивает вывод `./JScript` с Node.js.
Проверяются арифметика, строки, массивы, объекты, Map/Set, BigInt, typed
arrays/DataView, RegExp, JSON, классы и ограниченные циклы. При расхождении
печатает seed, категорию и полный исходник для воспроизведения.

Node используется только как эталон для поддерживаемого подмножества; если
node не установлен, скрипт сообщает skip и завершается с кодом 0. Для явного
требования Node передайте --require-node.
"""
from __future__ import annotations

import argparse
import json
import random
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_ENGINE = ROOT / "JScript"
NODE_PRELUDE = (
    "globalThis.print=function(){"
    "console.log(Array.prototype.map.call(arguments,String).join(' '));"
    "};eval(process.argv[1]);"
)


def js_str(value: str) -> str:
    return json.dumps(value, ensure_ascii=False)


def emit(expr: str) -> str:
    return "print(JSON.stringify(%s));\n" % expr


def gen_arith(rng: random.Random) -> str:
    def expr(depth: int) -> str:
        if depth <= 0 or rng.random() < 0.35:
            return "(%d)" % rng.randint(-9, 9)
        op = rng.choice(["+", "-", "*", "%", "&", "|", "^", "<<", ">>"])
        return "(%s %s %s)" % (expr(depth - 1), op, expr(depth - 1))

    values = [expr(3) for _ in range(4)]
    extras = [
        "Math.imul(%d, %d)" % (rng.randint(-10, 10), rng.randint(-10, 10)),
        "Math.clz32(%d)" % rng.randint(0, 1000),
        "Math.trunc((%d) / %d)" % (rng.randint(-100, 100), rng.choice([2, 3, 4, 5])),
        "Math.floor((%d) / %d)" % (rng.randint(-100, 100), rng.choice([2, 3, 4, 5])),
        "Math.ceil((%d) / %d)" % (rng.randint(-100, 100), rng.choice([2, 3, 4, 5])),
        "Math.abs(%d)" % rng.randint(-100, 100),
        "((%d) ** %d)" % (rng.randint(-5, 5), rng.randint(0, 4)),
    ]
    values.extend(rng.choice(extras) for _ in range(2))
    return emit("[" + ",".join(values) + "]")


def rand_text(rng: random.Random, max_len: int = 12) -> str:
    alphabet = "abcXYZ01 _-"
    return "".join(rng.choice(alphabet) for _ in range(rng.randint(0, max_len)))


def gen_strings(rng: random.Random) -> str:
    s = rand_text(rng)
    sub = rand_text(rng, 4)
    n = rng.randint(0, 3)
    pad = rng.randint(0, 14)
    ch = rng.choice(["0", "x", "*"])
    start = rng.randint(-len(s) - 2, len(s) + 2)
    end = rng.randint(-len(s) - 2, len(s) + 2)
    lo = rng.randint(0, len(s) + 2)
    hi = rng.randint(lo, len(s) + 4)
    exprs = [
        "%s.slice(%d, %d)" % (js_str(s), start, end),
        "%s.substring(%d, %d)" % (js_str(s), lo, hi),
        "%s.indexOf(%s)" % (js_str(s), js_str(sub)),
        "%s.lastIndexOf(%s)" % (js_str(s), js_str(sub)),
        "%s.includes(%s)" % (js_str(s), js_str(sub)),
        "%s.startsWith(%s)" % (js_str(s), js_str(sub)),
        "%s.endsWith(%s)" % (js_str(s), js_str(sub)),
        "%s.repeat(%d)" % (js_str(s), n),
        "%s.padStart(%d, %s)" % (js_str(s), pad, js_str(ch)),
        "%s.padEnd(%d, %s)" % (js_str(s), pad, js_str(ch)),
        "%s.trim()" % js_str("  " + s + " \t"),
        "%s.toUpperCase()" % js_str(s),
        "%s.toLowerCase()" % js_str(s),
        "%s.split(%s).join(\"|\")" % (js_str(s), js_str(sub)),
        "%s.replace(%s, \"Z\")" % (js_str(s), js_str(sub)),
        "%s.at(%d)" % (js_str(s), rng.randint(-len(s) - 2, len(s) + 2)),
        "%s.charCodeAt(%d)" % (js_str(s), rng.randint(-2, len(s) + 2)),
        "%s.codePointAt(%d)" % (js_str(s), rng.randint(-2, len(s) + 2)),
    ]
    return emit("[" + ",".join(exprs) + "]")


def gen_arrays(rng: random.Random) -> str:
    arr = [rng.randint(-9, 9) for _ in range(rng.randint(0, 8))]
    a = "[" + ",".join(str(x) for x in arr) + "]"
    k = rng.randint(-3, 3)
    m = rng.choice([2, 3, 4, 5])
    v = rng.randint(-9, 9)
    i = rng.randint(-len(arr) - 2, len(arr) + 2)
    j = rng.randint(-len(arr) - 2, len(arr) + 2)
    exprs = [
        "%s.map(function(x){return x * %d;})" % (a, k),
        "%s.filter(function(x){return x %% %d === 0;})" % (a, m),
        "%s.reduce(function(p, c){return p + c;}, %d)" % (a, v),
        "%s.slice(%d, %d)" % (a, i, j),
        "%s.concat(%s)" % (a, a),
        "%s.slice().reverse()" % a,
        "%s.slice().sort(function(x,y){return x-y;})" % a,
        "%s.flatMap(function(x){return [x, x + 1];})" % a,
        "%s.indexOf(%d)" % (a, v),
        "%s.lastIndexOf(%d)" % (a, v),
        "%s.includes(%d)" % (a, v),
        "%s.at(%d)" % (a, i),
        "%s.find(function(x){return x > %d;})" % (a, v),
        "%s.findLast(function(x){return x < %d;})" % (a, v),
        "%s.every(function(x){return x > %d;})" % (a, v),
        "%s.some(function(x){return x === %d;})" % (a, v),
        "%s.join(\",\")" % a,
        "Array.from(%s, function(x){return x * 2;})" % a,
        "%s.slice().fill(%d, %d, %d)" % (a, v, i, j),
    ]
    return emit("[" + ",".join(exprs) + "]")


def gen_objects(rng: random.Random) -> str:
    keys = ["a", "b", "c", "d"]
    pairs = []
    for key in keys:
        if rng.random() < 0.8:
            pairs.append("%s:%d" % (key, rng.randint(-9, 9)))
    obj = "{" + ",".join(pairs) + "}"
    missing = rng.choice(["z", "nope", "q"])
    return (
        "var o = %s;\n"
        "var {a: aa, b: bb = 7} = o;\n"
        "var spread = Object.assign({}, o, {extra: %d});\n"
        "print(JSON.stringify([\n"
        "  Object.keys(o), Object.values(o), Object.entries(o),\n"
        "  o.a, o[%s], o?.a, o.%s?.deep, (o.a ?? %d),\n"
        "  aa, bb, spread, {...o, c: %d}\n"
        "]));\n"
        % (
            obj,
            rng.randint(-9, 9),
            js_str("a"),
            missing,
            rng.randint(-9, 9),
            rng.randint(-9, 9),
        )
    )


def gen_collections(rng: random.Random) -> str:
    pairs = []
    for _ in range(rng.randint(0, 5)):
        key = rng.choice(["a", "b", "c", "x", "y"])
        pairs.append("[%s, %d]" % (js_str(key), rng.randint(-9, 9)))
    set_vals = [rng.randint(-5, 5) for _ in range(rng.randint(0, 6))]
    key = rng.choice(["a", "b", "c", "x", "y", "missing"])
    val = rng.randint(-9, 9)
    return (
        "var m = new Map([%s]);\n"
        "m.set(%s, %d);\n"
        "m.delete(%s);\n"
        "var s = new Set([%s]);\n"
        "s.add(%d);\n"
        "s.delete(%d);\n"
        "print(JSON.stringify({\n"
        "  m: Array.from(m), keys: Array.from(m.keys()),\n"
        "  values: Array.from(m.values()), has: m.has(%s), size: m.size,\n"
        "  s: Array.from(s), shas: s.has(%d), ssize: s.size\n"
        "}));\n"
        % (
            ",".join(pairs),
            js_str(key),
            val,
            js_str(key),
            ",".join(str(x) for x in set_vals),
            rng.randint(-5, 5),
            rng.randint(-5, 5),
            js_str(key),
            rng.randint(-5, 5),
        )
    )


def gen_bigint(rng: random.Random) -> str:
    a = rng.randint(-1000, 1000)
    b = rng.randint(1, 30)
    c = rng.randint(0, 5)
    shift = rng.randint(0, 8)
    return (
        "var a = BigInt(%d), b = BigInt(%d);\n"
        "var x = (a + b) * b - a;\n"
        "print(JSON.stringify([\n"
        "  String(x), String(a / b), String(a %% b), String(-a),\n"
        "  String((a & b) | (a ^ b)), String(a << BigInt(%d)),"
        " String(a >> BigInt(%d)),\n"
        "  String(a < b), String(a === BigInt(%d)),\n"
        "  String(BigInt.asIntN(64, x)), String(BigInt.asUintN(64, x)),\n"
        "  String((b ** BigInt(%d))), String(a.toString(16))\n"
        "]));\n"
        % (a, b, shift, shift, a, c)
    )


def gen_typed_arrays(rng: random.Random) -> str:
    cls = rng.choice(["Uint8Array", "Int16Array", "Uint32Array", "Int32Array"])
    vals = [rng.randint(-200, 255) for _ in range(rng.randint(0, 7))]
    arr = "[" + ",".join(str(x) for x in vals) + "]"
    i = rng.randint(-len(vals) - 2, len(vals) + 2)
    j = rng.randint(-len(vals) - 2, len(vals) + 2)
    v1 = rng.randint(-1000, 1000)
    v2 = rng.randint(0, 65535)
    return (
        "var ta = new %s(%s);\n"
        "var buf = new ArrayBuffer(8);\n"
        "var dv = new DataView(buf);\n"
        "dv.setInt32(0, %d);\n"
        "dv.setUint16(4, %d);\n"
        "print(JSON.stringify([\n"
        "  Array.from(ta), Array.from(ta.slice(%d, %d)),\n"
        "  Array.from(ta.map(function(x){return x + 1;})),\n"
        "  Array.from(ta.filter(function(x){return x %% 2 === 0;})),\n"
        "  ta.length, ta.at(%d), ta.join(\",\"),\n"
        "  dv.getInt32(0), dv.getUint16(4)\n"
        "]));\n"
        % (cls, arr, v1, v2, i, j, i)
    )


def gen_regexp(rng: random.Random) -> str:
    patterns = [
        "a+",
        "[a-c]+",
        "(ab|cd)*",
        "^[a-z]+$",
        "(\\d+)-(\\d+)",
        "(?<w>[a-z]+)!",
        "\\w+",
        "a{2,4}",
        "[^0-9]+",
        "(?:ab)+c",
        "\\bfoo\\b",
        "(?=a)a",
        "(?<=a)b",
        "a*?b",
    ]
    subjects = [
        "aaab",
        "ab12-34cd",
        "foo bar",
        "abc!",
        "xyz",
        "aab",
        "12-345",
        "abababc",
        "hello",
        "a-b-c",
        "",
    ]
    pattern = rng.choice(patterns)
    subject = rng.choice(subjects)
    flags = rng.choice(["", "g", "i", "m", "s", "u"])
    p = js_str(pattern)
    s = js_str(subject)
    f = js_str(flags)
    return (
        "var p = %s, s = %s, f = %s;\n"
        "var t = new RegExp(p, f);\n"
        "var m = new RegExp(p, f).exec(s);\n"
        "var g = s.match(new RegExp(p, f));\n"
        "print(JSON.stringify([\n"
        "  t.test(s),\n"
        "  m === null ? null : [Array.from(m), m.index, m.groups || null],\n"
        "  g === null ? null : Array.from(g),\n"
        "  s.replace(new RegExp(p, f), \"X\"),\n"
        "  s.split(new RegExp(p, f))\n"
        "]));\n"
        % (p, s, f)
    )


def rand_json(rng: random.Random, depth: int = 0):
    if depth >= 3 or rng.random() < 0.45:
        kind = rng.randrange(4)
        if kind == 0:
            return rng.randint(-100, 100)
        if kind == 1:
            return rand_text(rng, 6)
        if kind == 2:
            return rng.choice([True, False])
        return None
    if rng.random() < 0.5:
        return [rand_json(rng, depth + 1) for _ in range(rng.randint(0, 4))]
    obj = {}
    for key in rng.sample(["a", "b", "c", "d", "e"], rng.randint(0, 4)):
        obj[key] = rand_json(rng, depth + 1)
    return obj


def gen_json(rng: random.Random) -> str:
    value = rand_json(rng)
    lit = json.dumps(value, ensure_ascii=False, separators=(",", ":"))
    return emit("JSON.parse(JSON.stringify(%s))" % lit)


def gen_language(rng: random.Random) -> str:
    base = rng.randint(-20, 20)
    step = rng.randint(1, 7)
    n = rng.randint(0, 12)
    return (
        "class Box {\n"
        "  constructor(x) { this.x = x; }\n"
        "  get doubled() { return this.x * 2; }\n"
        "  static make(x) { return new Box(x); }\n"
        "}\n"
        "const add = (a, b = %d) => a + b;\n"
        "function sum(n) {\n"
        "  let s = %d;\n"
        "  for (let i = 0; i < n; i++) {\n"
        "    if (i %% 2 === 0) s += i * %d; else s -= i;\n"
        "  }\n"
        "  return s;\n"
        "}\n"
        "const b = Box.make(%d);\n"
        "print(JSON.stringify([\n"
        "  add(%d), add(%d, %d), sum(%d), b.x, b.doubled,\n"
        "  [1, 2, 3].map((x) => x + %d).filter((x) => x > %d),\n"
        "  {a: 1, ...{b: 2}, c: add(3, 4)}.c\n"
        "]));\n"
        % (
            step,
            base,
            step,
            base,
            rng.randint(-9, 9),
            rng.randint(-9, 9),
            step,
            n,
            step,
            rng.randint(-5, 10),
        )
    )


GENERATORS = [
    ("arith", gen_arith),
    ("strings", gen_strings),
    ("arrays", gen_arrays),
    ("objects", gen_objects),
    ("collections", gen_collections),
    ("bigint", gen_bigint),
    ("typed_arrays", gen_typed_arrays),
    ("regexp", gen_regexp),
    ("json", gen_json),
    ("language", gen_language),
]


def run_program(cmd: list[str], timeout: float):
    try:
        proc = subprocess.run(
            cmd,
            cwd=str(ROOT),
            text=True,
            capture_output=True,
            timeout=timeout,
        )
    except subprocess.TimeoutExpired:
        return None, "", "timeout after %ss" % timeout
    return proc.returncode, proc.stdout, proc.stderr


def normalize(text: str) -> str:
    return text.replace("\r\n", "\n").replace("\r", "\n").rstrip("\n")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Differential fuzzing of CorvusJS against Node.js."
    )
    parser.add_argument("--cases", type=int, default=200)
    parser.add_argument("--seed", type=int, default=20261222)
    parser.add_argument("--engine", default=str(DEFAULT_ENGINE))
    parser.add_argument("--node", default=shutil.which("node"))
    parser.add_argument("--timeout", type=float, default=5.0)
    parser.add_argument("--require-node", action="store_true")
    parser.add_argument("--max-failures", type=int, default=5)
    args = parser.parse_args()

    if not Path(args.engine).is_file():
        print("FAIL: engine not found: %s" % args.engine)
        return 1
    if not args.node:
        if args.require_node:
            print("FAIL: node not found")
            return 1
        print("skip: node not found (differential fuzzing skipped)")
        return 0

    rng = random.Random(args.seed)
    failures = 0
    for index in range(args.cases):
        category, generator = GENERATORS[index % len(GENERATORS)]
        source = generator(rng)
        js_rc, js_out, js_err = run_program(
            [str(args.engine), "-e", source], args.timeout
        )
        node_rc, node_out, node_err = run_program(
            [args.node, "-e", NODE_PRELUDE, source], args.timeout
        )
        if (
            js_rc != 0
            or node_rc != 0
            or normalize(js_out) != normalize(node_out)
        ):
            failures += 1
            print(
                "FAIL case %d category=%s seed=%d"
                % (index, category, args.seed)
            )
            print("--- source ---")
            print(source, end="")
            print("--- jscript rc=%s ---" % js_rc)
            print(js_out, end="")
            if js_err:
                print("stderr:", js_err, end="")
            print("--- node rc=%s ---" % node_rc)
            print(node_out, end="")
            if node_err:
                print("stderr:", node_err, end="")
            if failures >= args.max_failures:
                break

    if failures:
        print("fuzz_compare failed: %d mismatch(es)" % failures)
        return 1
    print("fuzz_compare ok: %d cases, seed=%d" % (args.cases, args.seed))
    return 0


if __name__ == "__main__":
    sys.exit(main())
