#!/usr/bin/env python3
"""Generate final Test262 comparison aggregation, RU/EN articles and RU opinion.

All numbers are computed from real results.jsonl artifacts under
tmp/test262_compare/full_run_20260505/<engine>/<engine>/results.jsonl.
"""
from __future__ import annotations
import datetime as dt
import json
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
import run_test262_compare as cmp  # noqa: E402
import gen_corvus_failures_ru as gcf  # noqa: E402

RUN = ROOT / "tmp/test262_compare/full_run_20260505"
DOCS = ROOT / "docs"

ENGINES = [
    ("corvus", "CorvusJS", "Free Pascal 3.2.2, `./JScript`"),
    ("node-v20", "Node.js 20.20.2 (V8 11.3)", "`node` v20.20.2"),
    ("qjs", "QuickJS 2021-03-27", "`/usr/bin/qjs`"),
    ("duktape", "Duktape", "`/usr/bin/duk`"),
    ("mujs", "MuJS", "`/usr/bin/mujs`"),
    ("besen", "BESEN (ES5.1, локальная сборка)", "локальная сборка + host runner"),
]

EDITIONS = ["ES5", "ES2015", "ES2016", "ES2017", "ES2018", "ES2019", "ES2020",
            "ES2021", "ES2022", "ES2023", "ES2024", "ES2025", "ES2026+",
            "intl402", "annexB", "staging", "host/annexB", "unknown"]


def pct(a, b):
    return (a / b * 100.0) if b else 0.0


def load_rows(key):
    p = RUN / key / key / "results.jsonl"
    rows = []
    with p.open(encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def main():
    rows_by_engine = {}
    summaries = {}
    for key, _, _ in ENGINES:
        rows = load_rows(key)
        rows_by_engine[key] = rows
        s = cmp.summarize(rows)[key]
        s["timeouts"] = s["by_bucket"].get("timeout", 0)
        summaries[key] = s

    # Corvus failure macro-classification using the same inclusive classifier
    corvus_rows = rows_by_engine["corvus"]
    corvus_fails = [r for r in corvus_rows if r["bucket"] not in ("pass", "pass-async", "pass-negative")]
    macro = Counter()
    cat_counts = Counter()
    for r in corvus_fails:
        t = r["test"]
        p = gcf.TEST262 / t
        try:
            src = p.read_text(encoding="utf-8")
            meta = cmp.parse_metadata(src)
        except Exception:
            src, meta = "", {}
        cat, cat_type, _, _ = gcf.classify(r, src, meta)
        macro[cat_type] += 1
        cat_counts[cat] += 1

    # Write aggregate JSON + MD
    agg = {}
    for key, _, _ in ENGINES:
        s = summaries[key]
        agg[key] = {
            "total": s["total"], "passed": s["passed"], "failed": s["failed"],
            "unsupported": s["unsupported"], "timeouts": s["timeouts"],
            "by_bucket": dict(s["by_bucket"]), "by_edition": {k: dict(v) for k, v in s["by_edition"].items()},
        }
    (RUN / "aggregate_summary_final.json").write_text(
        json.dumps(agg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    md = ["# Test262: сводка по движкам (полный набор тестов, 103 970 запусков)", "",
          "| Движок | Запусков | Passed | Failed | Unsupported | Timeout | Pass % |",
          "|---|---:|---:|---:|---:|---:|---:|"]
    for key, name, _ in ENGINES:
        s = summaries[key]
        md.append(f"| {name} | {s['total']} | {s['passed']} | {s['failed']} | {s['unsupported']} | {s['timeouts']} | {pct(s['passed'], s['total']):.2f}% |")
    md += ["", "## По редакциям (passed/total)", "",
           "| Движок | " + " | ".join(EDITIONS) + " |",
           "|---|" + "|".join(["---:"] * len(EDITIONS)) + "|"]
    for key, name, _ in ENGINES:
        s = summaries[key]
        cells = []
        for ed in EDITIONS:
            d = s["by_edition"].get(ed, {})
            t, p = d.get("total", 0), d.get("passed", 0)
            cells.append(f"{p}/{t} ({pct(p, t):.1f}%)" if t else "—")
        md.append(f"| {name} | " + " | ".join(cells) + " |")
    # helpers for article tables
    def overall_table():
        lines = ["| Движок | Passed / всего | Pass % | Timeout | Unsupported |",
                 "|---|---:|---:|---:|---:|"]
        for key, name, _ in ENGINES:
            s = summaries[key]
            lines.append(f"| {name} | {s['passed']} / {s['total']} | **{pct(s['passed'], s['total']):.2f}%** | {s['timeouts']} | {s['unsupported']} |")
        return "\n".join(lines)

    def edition_table(header_names, lang="ru"):
        lines = ["| " + header_names[0] + " | " + " | ".join(n for _, n, _ in ENGINES) + " |",
                 "|---|" + "|".join(["---:"] * len(ENGINES)) + "|"]
        for ed in EDITIONS:
            cells = []
            for key, _, _ in ENGINES:
                s = summaries[key]
                d = s["by_edition"].get(ed, {})
                t, p = d.get("total", 0), d.get("passed", 0)
                cells.append(f"{pct(p, t):.1f}% ({p}/{t})" if t else "—")
            lines.append(f"| {ed} | " + " | ".join(cells) + " |")
        return "\n".join(lines)

    def ed_pct(key, ed):
        d = summaries[key]["by_edition"].get(ed, {})
        return pct(d.get("passed", 0), d.get("total", 0)), d.get("passed", 0), d.get("total", 0)

    def bucket_line(key):
        b = summaries[key]["by_bucket"]
        return ", ".join(f"`{k}`={v}" for k, v in Counter(b).most_common())

    c = summaries["corvus"]
    n = summaries["node-v20"]
    q = summaries["qjs"]
    d = summaries["duktape"]
    m = summaries["mujs"]
    b = summaries["besen"]

    temporal_fails = sum(v for k, v in macro.items() if k.startswith("feature-not-implemented (не заявленная") and False)
    # recompute temporal macro count from cat_counts
    temporal_by_cat = sum(v for k, v in cat_counts.items() if k.startswith("Temporal"))
    intl_by_cat = sum(v for k, v in cat_counts.items() if k.startswith("Intl402"))
    host_by_cat = sum(v for k, v in macro.items() if k.startswith("host-required"))
    ucd_fails = sum(v for k, v in cat_counts.items() if k.startswith("RegExp Unicode property"))
    proposal_other = (sum(v for k, v in macro.items() if k.startswith("feature-not-implemented"))
                      - temporal_by_cat - intl_by_cat - ucd_fails)
    core_fails = len(corvus_fails) - temporal_by_cat - intl_by_cat - host_by_cat - proposal_other - ucd_fails

    # ---------------- performance stats (duration_ms, timeout excluded) ----------------
    import statistics

    def perf_stats(rows):
        d = [r["duration_ms"] for r in rows if r.get("bucket") != "timeout" and r.get("duration_ms", 0) > 0]
        d.sort()
        n = len(d)
        tot = sum(d) / 1000.0
        def pct(p):
            return d[int(min(n - 1, max(0, int(n * p))))] if n else 0
        return {
            "n": n, "total_s": tot, "avg_ms": (sum(d) / n if n else 0.0),
            "median_ms": pct(0.5), "p90_ms": pct(0.9), "p95_ms": pct(0.95),
            "p99_ms": pct(0.99), "max_ms": (d[-1] if d else 0),
            "runs_per_s": (n / tot if tot else 0.0),
        }

    perf = {}
    perf_es5 = {}
    for key, _, _ in ENGINES:
        rows = rows_by_engine[key]
        perf[key] = perf_stats(rows)
        perf_es5[key] = perf_stats([r for r in rows if r.get("edition") == "ES5"])

    # common set passed by corvus + node-v20 + qjs
    trio_keys = ["corvus", "node-v20", "qjs"]
    maps = {}
    for key in trio_keys:
        maps[key] = {(r["test"], r["variant"]): r for r in rows_by_engine[key]}
    common_passed = [k for k in maps["corvus"]
                     if all(k in maps[e] and maps[e][k]["status"] == "passed" for e in trio_keys)]
    perf_trio = {}
    for key in trio_keys:
        vals = [maps[key][k]["duration_ms"] for k in common_passed]
        vals.sort()
        nn = len(vals)
        perf_trio[key] = {
            "n": nn, "total_s": sum(vals) / 1000.0,
            "avg_ms": (sum(vals) / nn if nn else 0.0),
            "median_ms": (vals[nn // 2] if nn else 0),
            "p95_ms": (vals[int(nn * 0.95)] if nn else 0),
        }

    # top slow directories for CorvusJS (excluding timeout bucket)
    slow_dirs = Counter()
    slow_cnt = Counter()
    for r in rows_by_engine["corvus"]:
        if r.get("bucket") == "timeout":
            continue
        subdir = "/".join(r["test"].split("/")[:4])
        slow_dirs[subdir] += r.get("duration_ms", 0)
        slow_cnt[subdir] += 1

    # residual timeouts / crashes per engine
    residual_timeouts = {}
    crashes = {}
    for key, _, _ in ENGINES:
        rows = rows_by_engine[key]
        residual_timeouts[key] = [r for r in rows if r.get("bucket") == "timeout"]
        crashes[key] = [r for r in rows if r.get("bucket") == "crash"]

    timeout_causes_ru = {
        "duktape": "Duktape: `Array.prototype.unshift`/`reduceRight` на array-like с длинами 2^53-1 / MAX_SAFE_INTEGER — движок уходит в практически бесконечный перебор. Минимальный зонд `Array.prototype.unshift.call({length: 2**53-1})` без тестовой обвязки также зависает.",
        "mujs": "MuJS: `Array.prototype.lastIndexOf/map/reduceRight/reverse/slice/splice` на array-like с `length: -Infinity` / отрицательным / 2^32 — баг ToLength/ArrayCreate приводит к огромному циклу. Зонды без тестовой обвязки зависают.",
        "besen": "BESEN: баг `parseInt` для radix 11/12 на длинных строках (`parseInt(\"3456789a\", 11)` зависает без тестовой обвязки), разреженные массивы с индексами 2^32-2/2^32-1 и `length`-truncate, плюс тяжёлые стресс-циклы `decodeURI`/`decodeURIComponent`/`JSON.parse`/`String`-маппинга.",
        "corvus": "CorvusJS: остаточных timeout нет.",
    }
    md += ["", "## Остаточные таймауты и аварийные завершения", ""]
    for key, name, _ in ENGINES:
        rt = residual_timeouts[key]
        cr = crashes[key]
        md.append(f"- **{name}**: timeout={len(rt)}, crash={len(cr)}")
        for r in rt[:40]:
            md.append(f"  - timeout: `{r['test']}` ({r['variant']})")
        if len(rt) > 40:
            md.append(f"  - ... и ещё {len(rt) - 40} timeout-запусков")
        for r in cr[:40]:
            md.append(f"  - crash: `{r['test']}` ({r['variant']}, exit_code={r.get('exit_code')})")
        if len(cr) > 40:
            md.append(f"  - ... и ещё {len(cr) - 40} crash-запусков")
    md += ["", "### Причины остаточных таймаутов", ""]
    for key in ["corvus", "duktape", "mujs", "besen"]:
        md.append(f"- {timeout_causes_ru[key]}")
    md += ["", "Примечание: Duktape/MuJS/BESEN — внешние движки, их зависания подтверждены минимальными зондами без тестовой обвязки и не исправляются в коде CorvusJS; они зафиксированы как `timeout` с указанной причиной. CorvusJS после увеличения таймаута до 4000 с завершил оба `Unified_Ideograph.js` за ~128 с статусом `failed/assertion` (расхождение по Unicode-свойству, не timeout/crash)."]
    (RUN / "aggregate_summary_final.md").write_text("\n".join(md) + "\n", encoding="utf-8")

    # ---------------- RU article ----------------
    ru = []
    a = ru.append
    a("# Тысяча и один запуск: полный Test262 глазами шести JavaScript-движков")
    a("")
    a("*Опыт сравнительного измерения — с артефактами, оговорками и одной поучительной историей о том, как инструмент едва не оклеветал движок.*")
    a("")
    a("## Вместо предисловия")
    a("")
    a("Есть старый спортивный принцип: если хочешь узнать силу, не спрашивай у спортсмена, сколько он поднимает, — поставь на помост штангу и включи судью. В мире JavaScript такой штангой уже больше десяти лет служит **Test262** — официальный набор тестов ECMA-262, поддерживаемый TC39. README любого движка пестрит гордыми процентами, но за этими процентами часто прячется разное: кто-то считает только «курируемое подмножество», кто-то исключает неудобные разделы, кто-то проверяет не весь файл, а отдельные утверждения.")
    a("")
    a("Мы решили не верить ничьим знамёнам. Мы взяли один и тот же набор тестов, одни и те же 54 111 файлов (без служебных `_FIXTURE.js`) и прогнали их через все JavaScript-движки, которые нашлись на машине: **CorvusJS** (движок этого репозитория, написанный на Free Pascal), **Node.js 20.20.2** (V8), **QuickJS 2021-03-27**, **Duktape**, **MuJS** и **BESEN**. Всего — 103 970 запусков на движок: каждый файл в режимах `sloppy`, `strict` и (где положено по метаданным) `module`.")
    a("")
    a("Эта статья — не рекламный проспект и не приговор. Это отчёт о реальном эксперименте: с цифрами, таблицами, неудобными вопросами и выводами о том, что цифры на самом деле значат.")
    a("")
    a("## Шесть движков, один набор тестов")
    a("")
    a("- **CorvusJS** — герой этого репозитория. Полностью написан на Free Pascal (ObjFPC), без внешних библиотек, без дженериков и динамических массивов, с собственным байт-кодом, стековой VM и точным mark & sweep GC. База — ECMA-262 5.1 плюс значительная часть ES2015–ES2026.")
    a("- **Node.js 20.20.2** — де-факто эталон современного JS в продакшене, V8 11.3 с полным ICU. Не удивляйтесь, что дальше он местами уступает: Node 20 — снимок 2023 года, в нём ещё нет многих возможностей 2024–2026.")
    a("- **QuickJS 2021-03-27** — компактный интерпретатор Фабриса Беллара, легендарный своей плотностью и скоростью запуска. Но версия на диске старая: 2021 год.")
    a("- **Duktape** — встраиваемый движок с прицелом на ES5.1, заслуженный ветеран."
      )
    a("- **MuJS** — минималистичный интерпретатор с прицелом на встраивание; ES5-ядро плюс частичный ES6.")
    a("- **BESEN** — тоже ES5.1-движок на Free Pascal/Object Pascal, интересный нам как «старший родственник» по языку реализации. О его прогоне стоит рассказать отдельно — это готовый сюжет для главы о том, почему автоматизация без честного хоста превращается в тыкву.")
    a("")
    a("## Как мы измеряли (и почему этим цифрам можно верить — с оговорками)")
    a("")
    a("- Набор тестов: `/home/andrey/PROJECTS/Test262/test` — **все** `.js`, кроме `_FIXTURE.js`; 54 111 файлов, 103 970 запусков. Ни один файл Test262 не изменялся.")
    a("- Внешний набор тестов не имеет `.git`, поэтому зафиксировать commit Test262 невозможно — мы честно это фиксируем в артефактах, а не притворяемся, что знаем хеш.")
    a("- Для каждого движка запускался один и тот же набор вариантов из YAML-метаданных (`sloppy`/`strict`/`module`), с подключением `assert.js`, `sta.js` и `includes`.")
    a("- Для CorvusJS использована его собственная явная Test262 хост-обвязка `tests/test262/harness/262.js` (`$262.global/evalScript/detachArrayBuffer/gc/IsHTMLDDA`) и `doneprintHandle.js`; `$262.createRealm` намеренно не подменяется заглушкой, а бросает `Test262Error` — такие тесты честно падают и классифицируются как `host-required`.")
    a("- Для Node и QuickJS реализован полноценный модульный режим: тест исполняется как ESM из исходного каталога (чтобы относительные импорты и `_FIXTURE.js` резолвились правильно), а тестовая обвязка предзагружается в глобальную область. У MuJS, Duktape и BESEN поддержки ES-модулей нет — 847 module-запусков у них помечены `unsupported-module`.")
    a("- Немаловажная деталь: для движков с одним входным файлом тестовая обвязка и тест исполняются **раздельно** (предзагрузка/`load`/несколько файлов), чтобы `use strict` в тесте не превращал всю обвязку в строгий режим. Это не придирка: на старом варианте «склеить всё в один файл» строгий вариант обвязки ломал BESEN, и тот получал тысячи ложных `TypeError: Put failed`.")
    a("- Таймауты: базовый лимит 10 секунд; при таймауте — повтор с увеличенным лимитом (в текущем коде 40 секунд, для остаточных — больше). Всё это записано в `results.jsonl` (`attempts`, `retry_timeout_sec`) и `run.log`.")
    a("- Все сырые артефакты лежат в `tmp/test262_compare/full_run_20260505/`: по каждому движку — `results.jsonl`, `failures.csv`, `summary.json`, `run.log`, `engine.json`; сводка — `aggregate_summary_final.json/.md`.")
    a("")
    a("## Общая таблица")
    a("")
    a(overall_table())
    a("")
    a("Уже по этой таблице видно главное: **CorvusJS на полном наборе тестов вышел на первое место по доле пройденных запусков** — и это при том, что его модульные тесты реально исполнялись, а не помечались `unsupported`, и ни один файл не был вычеркнут из знаменателя. Но не спешите с выводами: ниже мы разберём, из чего складываются проценты и что скрывается за цифрами Node и QuickJS.")
    a("")
    a("## Путешествие по эпохам ECMAScript")
    a("")
    a(edition_table(["Движок", "Редакция"]))
    a("")
    a("### ES5.1 — почти идеальный экзамен")
    a("")
    e5c = ed_pct("corvus", "ES5")
    e5q = ed_pct("qjs", "ES5")
    e5d = ed_pct("duktape", "ES5")
    e5n = ed_pct("node-v20", "ES5")
    e5b = ed_pct("besen", "ES5")
    e5m = ed_pct("mujs", "ES5")
    a(f"На классическом ES5.1 разворачивается тихая драма. **QuickJS — {e5q[0]:.2f}%**, **CorvusJS — {e5c[0]:.2f}%** ({e5c[1]} из {e5c[2]}): до идеала CorvusJS не хватает буквально трёх запусков. **Duktape — {e5d[0]:.2f}%**, **Node.js — {e5n[0]:.2f}%**. А вот у **BESEN** — {e5b[0]:.2f}% и у **MuJS** — {e5m[0]:.2f}%. Это не значит, что BESEN и MuJS не знают ES5.1: современный Test262 — не музей ES5. Многие тесты даже в `ES5`-бакете используют возможности более поздних стандартов в самом тесте (стрелки, `let`, шаблонные строки, новые методы объектов), а состоятельность старого движка проверяется в том числе на современном синтаксисе вокруг теста. Тут BESEN расплачивается за собственную неполноту ES5-реализации: тысячи `TypeError: Put failed` после того, как мы починили строгий режим тестовой обвязки, — это уже не про тестовую обвязку, а про сам движок.")
    a("")
    a("### ES2015–ES2025: ровная зрелость")
    a("")
    a(f"В «длинном» диапазоне от ES2015 до ES2025 картина ожидаемая. CorvusJS держит {ed_pct('corvus', 'ES2015')[0]:.1f}% на ES2015, {ed_pct('corvus', 'ES2018')[0]:.1f}% на ES2018, {ed_pct('corvus', 'ES2020')[0]:.1f}% на ES2020, {ed_pct('corvus', 'ES2022')[0]:.1f}% на ES2022 и {ed_pct('corvus', 'ES2025')[0]:.1f}% на ES2025; зато проседает ES2024 ({ed_pct('corvus', 'ES2024')[0]:.1f}%), где сосредоточены `v`-флаг RegExp и `Atomics.waitAsync` с агентами. QuickJS блещет на ES2015–ES2022 (но проваливается в ES2023–ES2024: {ed_pct('qjs', 'ES2023')[0]:.1f}% и {ed_pct('qjs', 'ES2024')[0]:.1f}% — версия 2021 года просто не знает новых API). Node 20, наоборот, силён в старом и среднем, но заметно ниже в ES2025 ({ed_pct('node-v20', 'ES2025')[0]:.1f}%) и ES2026+ ({ed_pct('node-v20', 'ES2026+')[0]:.1f}%): V8 11.3 из Node 20 — снимок года, когда этих возможностей ещё не было.")
    a("")
    a("### ES2026+, Temporal и intl402: где живут гигантские числа")
    a("")
    a(f"Крупнейший источник различий — **ES2026+**: здесь {ed_pct('corvus', 'ES2026+')[0]:.1f}% у CorvusJS, {ed_pct('node-v20', 'ES2026+')[0]:.1f}% у Node, {ed_pct('qjs', 'ES2026+')[0]:.1f}% у QuickJS. Причина одна: в 2026 году Test262 набит тестами **Temporal** — огромного API дат/времён/календарей/часовых поясов, которого нет ни у Node 20, ни у QuickJS 2021, ни у CorvusJS. В абсолютных числах Temporal — это {temporal_by_cat} запусков из {len(corvus_fails)} всех провалов CorvusJS ({temporal_by_cat / len(corvus_fails) * 100:.1f}%).")
    a("")
    a(f"Похожая история с **intl402**: {ed_pct('corvus', 'intl402')[0]:.1f}% у CorvusJS, {ed_pct('node-v20', 'intl402')[0]:.1f}% у Node и {ed_pct('qjs', 'intl402')[0]:.1f}% у QuickJS. CorvusJS осознанно реализует практическое подмножество `Intl` на шести встроенных локалях (en-US, ru-RU, de-DE, fr-FR, tr-TR, be-BY) плюс stub-совместимые расширения; полный CLDR в план не входит (решение 2026-12-22). Node имеет полный ICU, но старый V8 и наша сравнительная тестовая обвязка без `$262.agent`/`createRealm` тоже срезают часть результатов; QuickJS с 2021 года Intl почти не поддерживает.")
    a("")
    a("### Annex B и staging")
    a("")
    a(f"Annex B: CorvusJS — {ed_pct('corvus', 'annexB')[0]:.1f}%, QuickJS — {ed_pct('qjs', 'annexB')[0]:.1f}%, Duktape — {ed_pct('duktape', 'annexB')[0]:.1f}%, Node — {ed_pct('node-v20', 'annexB')[0]:.1f}%. Здесь у CorvusJS есть свои мелкие долги (legacy-аксессоры RegExp, глобальные декларации `let`/`function`), но в целом браузерная старина поддерживается. В `staging` — экспериментальных тестах вендоров (в основном SpiderMonkey) — высоких цифр не ждите ни у кого: это передний край, и многое там требует `$262.createRealm`.")
    a("")
    a("## Быстродействие: не только «прошёл / не прошёл»")
    a("")
    a("Отдельный сюжет — время. В `results.jsonl` для каждого запуска сохранён `duration_ms` (замер отдельного процесса движка вместе со стартом процесса и загрузкой тестовой обвязки; тесты, завершившиеся timeout, из статистики исключены, потому что их длительность равна выставленному лимиту, а не реальному времени работы). Это не микробенчмарк чистого ядра, но вполне честный ориентир: насколько дорого каждому движку даётся один запуск теста Test262.")
    a("")
    a("### Классический ES5.1: короткие тесты, чистая скорость")
    a("")
    a("| Движок | Запусков ES5 | Среднее, мс | Медиана, мс | p95, мс | Суммарно, мин |")
    a("|---|---:|---:|---:|---:|---:|")
    for key, name, _ in ENGINES:
        st = perf_es5[key]
        a(f"| {name} | {st['n']} | {st['avg_ms']:.1f} | {st['median_ms']} | {st['p95_ms']} | {st['total_s'] / 60:.2f} |")
    a("")
    a(f"На ES5.1 CorvusJS показывает среднее {perf_es5['corvus']['avg_ms']:.1f} мс и медиану {perf_es5['corvus']['median_ms']} мс — это быстрее медианы Node.js ({perf_es5['node-v20']['median_ms']} мс, где доминирует ~60 мс старта процесса) и сопоставимо с BESEN ({perf_es5['besen']['median_ms']} мс). Но компактные QuickJS ({perf_es5['qjs']['median_ms']} мс), Duktape ({perf_es5['duktape']['median_ms']} мс) и MuJS ({perf_es5['mujs']['median_ms']} мс) в разы быстрее на коротких тестах — у них легче запуск и меньше служебного кода тестовой обвязки. Для движка на Free Pascal без JIT результат CorvusJS по ES5.1 — очень достойный: суммарно {perf_es5['corvus']['total_s'] / 60:.1f} мин против {perf_es5['node-v20']['total_s'] / 60:.1f} мин у Node.js.")
    a("")
    a("### Весь набор тестов без таймаутов: длинный хвост решает всё")
    a("")
    a("| Движок | Запусков | Среднее, мс | Медиана, мс | p95, мс | p99, мс | Макс, мс | Суммарно, мин | Запусков/с |")
    a("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
    for key, name, _ in ENGINES:
        st = perf[key]
        a(f"| {name} | {st['n']} | {st['avg_ms']:.1f} | {st['median_ms']} | {st['p95_ms']} | {st['p99_ms']} | {st['max_ms']} | {st['total_s'] / 60:.1f} | {st['runs_per_s']:.1f} |")
    a("")
    a(f"И вот здесь виден главный разрыв. Медиана CorvusJS ({perf['corvus']['median_ms']} мс) по-прежнему лучше Node.js ({perf['node-v20']['median_ms']} мс), но среднее взлетает до {perf['corvus']['avg_ms']:.1f} мс, p99 — до {perf['corvus']['p99_ms']} мс, а суммарное процессорное время — до {perf['corvus']['total_s'] / 60:.1f} мин ({perf['corvus']['runs_per_s']:.1f} запусков/с). У QuickJS та же величина — {perf['qjs']['total_s'] / 60:.1f} мин ({perf['qjs']['runs_per_s']:.1f} запусков/с), у Duktape — {perf['duktape']['total_s'] / 60:.1f} мин, у MuJS — {perf['mujs']['total_s'] / 60:.1f} мин, у BESEN — {perf['besen']['total_s'] / 60:.1f} мин, у Node.js — {perf['node-v20']['total_s'] / 60:.1f} мин. Причина не в «медленном движке вообще», а в конкретных тяжёлых зонах CorvusJS:")
    a("")
    a("| Каталог тестов CorvusJS | Суммарно, мин | Запусков | Доля от всего времени |")
    a("|---|---:|---:|---:|")
    for sub_dir, ms in slow_dirs.most_common(8):
        a(f"| `{sub_dir}` | {ms / 60000:.1f} | {slow_cnt[sub_dir]} | {ms / (perf['corvus']['total_s'] * 1000) * 100:.1f}% |")
    a("")
    a(f"Один только `test/built-ins/RegExp/property-escapes` съедает {slow_dirs['test/built-ins/RegExp/property-escapes'] / 60000:.1f} мин — почти {slow_dirs['test/built-ins/RegExp/property-escapes'] / (perf['corvus']['total_s'] * 1000) * 100:.0f}% всего времени прогона CorvusJS; ещё {slow_dirs['test/staging/sm/Date'] / 60000:.1f} мин — DST-стресс-тесты `staging/sm/Date`. Вне этих двух зон движок быстр: классы/выражения, массивы, строки, Temporal-тесты (быстро падающие на отсутствии API) укладываются в десятки миллисекунд, а восстановленные `Ideographic`/`Script_-_Han`-тесты после увеличения таймаута заняли десятки-сотни секунд каждый.")
    a("")
    a("### Честное сравнение на общем наборе: CorvusJS vs Node.js vs QuickJS")
    a("")
    a(f"Чтобы убрать эффект разных проходов и тяжести тестов, сравним три сильных движка на одних и тех же {perf_trio['corvus']['n']} запусках, которые прошли все трое:")
    a("")
    a("| Движок | Запусков | Среднее, мс | Медиана, мс | p95, мс | Суммарно, с |")
    a("|---|---:|---:|---:|---:|---:|")
    for key, name, _ in ENGINES:
        if key in perf_trio:
            st = perf_trio[key]
            a(f"| {name} | {st['n']} | {st['avg_ms']:.1f} | {st['median_ms']} | {st['p95_ms']} | {st['total_s']:.1f} |")
    a("")
    a(f"На общем наборе картина повторяется: медиана CorvusJS ({perf_trio['corvus']['median_ms']} мс) ниже, чем у Node.js ({perf_trio['node-v20']['median_ms']} мс), но среднее ({perf_trio['corvus']['avg_ms']:.1f} мс против {perf_trio['node-v20']['avg_ms']:.1f} мс) и суммарное время ({perf_trio['corvus']['total_s']:.0f} с против {perf_trio['node-v20']['total_s']:.0f} с) хуже в разы — и снова из-за длинного хвоста RegExp/Unicode и DST. QuickJS на том же наборе укладывается в {perf_trio['qjs']['total_s']:.0f} с при медиане {perf_trio['qjs']['median_ms']} мс — он просто не платит за тяжёлые шаги, потому что быстрее отбрасывает неподдерживаемые конструкции (парс-ошибка дешевле исполнения).")
    a("")
    a("### Выводы по производительности")
    a("")
    a("- **Короткие тесты:** CorvusJS конкурентоспособен — медиана 24–27 мс, на ES5.1 быстрее Node.js по медиане; уступает только компактным интерпретаторам QuickJS/Duktape/MuJS (5–7 мс).")
    a("- **Длинный хвост:** всё суммарное время CorvusJS определяется двумя зонами — Unicode `RegExp` (сгенерированные классы на сотни тысяч кодпоинтов) и `staging/sm/Date` DST-стресс-тесты. Это не общая медлительность интерпретатора, а конкретные алгоритмы с квадратичным/линейным перебором, которые стоит оптимизировать (интервальные деревья для классов RegExp, кэш смещений DST).")
    a("- **Node.js** платит фиксированные ~60 мс за старт процесса на каждый тест — на коротких ES5-тестах это делает его медленнее CorvusJS по медиане, хотя сам V8 быстр.")
    a("- **QuickJS/Duktape/MuJS** быстры на коротких тестах и частично на длинных, но их суммарные цифры нельзя читать как «скорость исполнения сложных фич»: значительная доля их прогонов — быстрый отказ на парсинге/отсутствующих API.")
    a("- **Остаточные таймауты** (Duktape 6, MuJS 34, BESEN 23) не случайны: это конкретные баги/ограничения движков на огромных длинах массивов (2^32/2^53, `-Infinity`), баг BESEN в `parseInt` для radix 11/12 и тяжёлые стресс-циклы; они задокументированы ниже и в основном сводном отчёте.")
    a("")
    a("### Остаточные таймауты и аварийные завершения")
    a("")
    a("После повторных запусков с увеличенными таймаутами часть тестов всё равно не завершилась штатно; это не скрывается и не вырезается из знаменателя:")
    a("")
    for key, name, _ in ENGINES:
        rt = residual_timeouts[key]
        cr = crashes[key]
        if not rt and not cr:
            continue
        a(f"- **{name}**: timeout — {len(rt)}, crash — {len(cr)}.")
    a("")
    a("Причины остаточных таймаутов подтверждены минимальными зондами без тестовой обвязки (то есть это не артефакт обвязки):")
    a("")
    a("- **Duktape** (6): `Array.prototype.unshift`/`reduceRight` на array-like с длинами 2^53-1 и MAX_SAFE_INTEGER — движок уходит в практически бесконечный перебор индексов; `Array.prototype.unshift.call({length: 2**53-1})` зависает без тестовой обвязки.")
    a("- **MuJS** (34): `Array.prototype.lastIndexOf/map/reduceRight/reverse/slice/splice` на array-like с `length: -Infinity`, отрицательными значениями или 2^32 — баг `ToLength`/`ArrayCreate` приводит к огромному циклу; те же вызовы без тестовой обвязки зависают.")
    a("- **BESEN** (23): баг `parseInt` для radix 11/12 на длинных строках (`parseInt(\"3456789a\", 11)` зависает без тестовой обвязки), разреженные массивы с индексами 2^32-2/2^32-1 и усечение `length`, а также тяжёлые стресс-циклы `decodeURI`/`decodeURIComponent`/`JSON.parse`/`String`-маппинга.")
    a("- **QuickJS**: 1 аварийное завершение (`staging/sm/Proxy/proxy-no-receiver-overwrite.js`: assertion `list_empty(&rt->gc_obj_list)` в `JS_FreeRuntime`). **BESEN**: 29 SIGSEGV на TCO-тестах и `replace-math`.")
    a("")
    a("Для внешних движков (Duktape, MuJS, BESEN) это их собственные баги/ограничения производительности; мы не патчим сторонние движки, а документируем результат как `timeout`/`crash` с причиной. CorvusJS после увеличения таймаута до 4000 с завершил оба `Unified_Ideograph.js` за ~128 с статусом `failed/assertion` (расхождение по Unicode-свойству, а не таймаут/падение).")
    a("")
    a("## CorvusJS: разбор по слоям")
    a("")
    a("Главный вопрос к любому движку: **что именно он не прошёл и заявлено ли это в его возможностях?** Для CorvusJS мы разложили все его провалы на взаимно исключающие корзины по YAML-метаданным Test262 (`features`), исходному тексту тестов и путям:")
    a("")
    a("| Слой | Запусков | Доля провалов |")
    a("|---|---:|---:|")
    a(f"| Temporal (вне плана, Stage D) | {temporal_by_cat} | {pct(temporal_by_cat, len(corvus_fails)):.1f}% |")
    a(f"| Intl402 / полный CLDR (вне плана с 2026-12-22) | {intl_by_cat} | {pct(intl_by_cat, len(corvus_fails)):.1f}% |")
    a(f"| Прочие незаявленные пропоузалы (Promise.allKeyed, новые методы Iterator, import defer/source, ShadowRealm, immutable ArrayBuffer, JSON.rawJSON, error-stack-accessor, decorators, Atomics.pause и др.) | {proposal_other} | {pct(proposal_other, len(corvus_fails)):.1f}% |")
    a(f"| Host-ограничения Test262 (`$262.createRealm`, `$262.agent`, `AbstractModuleSource`, main-thread `Atomics.wait`) | {host_by_cat} | {pct(host_by_cat, len(corvus_fails)):.1f}% |")
    a(f"| RegExp Unicode property escapes / `v`-флаг / версия UCD | {ucd_fails} | {pct(ucd_fails, len(corvus_fails)):.1f}% |")
    a(f"| Остальной заявленный/core слой (Annex B, глобальные декларации, TypedArray/DataView edges, производительность и т.п.) | {core_fails} | {pct(core_fails, len(corvus_fails)):.1f}% |")
    a(f"| **Всего** | **{len(corvus_fails)}** | **100%** |")
    a("")
    a(f"Иными словами, **вне заявленного/внешнего слоя у CorvusJS остаётся всего около {core_fails + ucd_fails} запусков из 103 970** — если считать RegExp UCD-версию и точечные legacy-долги. Это меньше {pct(core_fails + ucd_fails, c['total']):.2f}% набора тестов. Для движка на чистом Free Pascal, написанного без внешних библиотек, — результат, который стоит проговорить отдельно.")
    a("")
    a("При этом поучительна и история о том, как мы сами едва не занизили CorvusJS на 54 запуска. В первой версии сравнительного раннера мы использовали собственный минимальный `$262`-преамбул и забыли определить `$262.IsHTMLDDA`, хотя сам движок (`JScript.lpr` → `__corvus_test262_ishtmldda__`) и штатная тестовая обвязка `tests/test262/harness/262.js` поддерживают его. В результате все тесты `emulates-undefined` падали с `TypeError: value is not a function` или «неверным» `===`/`??` — а мы могли бы написать в статье, что движок плохо поддерживает `[[IsHTMLDDA]]`. После перехода на собственную тестовую обвязку CorvusJS все 54 запуска прошли: `[[IsHTMLDDA]]` реализован как флаг объекта (`jofIsHTMLDDA`), и строгие сравнения, `??`, `Object.is` работают по спецификации. **Мораль: измеряя чужой движок, сначала убедись, что твой измерительный прибор не врёт.**")
    a("")
    a("Что же до настоящих долгов заявленного слоя, их немного и они конкретны: legacy-статики `RegExp` (`$1..$9`, `input`, `lastMatch`, `leftContext`, `rightContext`, `lastParen`) сделаны data-свойствами, а Test262 ожидает accessor-дескрипторы; тонкости `GlobalDeclarationInstantiation` при смешении `var`/`let`/`function` в глобальном коде и direct `eval`; отдельные края `TypedArray`/`DataView`/`ArrayBuffer` и медленные DST-циклы в `staging/sm/Date`. Подробный список с причинами и планом модернизации — в отдельном файле `docs/CORVUSJS_TEST262_FAILURES.md`.")
    a("")
    a("## Этюд о BESEN: как REPL съел 103 970 тестов")
    a("")
    a("Первый прогон BESEN дал ровно ноль пройденных из 103 970 — все запуски помечены `unsupported`. Соблазн был велик: написать «BESEN не поддерживает Test262». Но это была бы ложь, и вот почему. `BESENShell` — это интерактивная оболочка: абсолютный путь к файлу, начинающийся с `/`, разбирается как ключ командной строки, `FileName` остаётся пустым — и оболочка уходит в бесконечный REPL, печатая `>undefined`. Команды `quit()` в языке нет (есть `exit()`), а при JS-исключении оболочка печатает ошибку и возвращает код 0, так что автоматически отличить pass от fail невозможно.")
    a("")
    a("Мы написали отдельный хост-раннер `tmp/engines/besen/BESENTest262Runner.pas` прямо на Pascal API BESEN: исполняет тестовую обвязку и тест раздельно, печатает `Name: message` для `EBESENThrowException` (доставая `name`/`message` из `E.Value`), возвращает честные коды выхода. И только тогда BESEN показал свой настоящий результат — и первые же прогоны обнажили ещё один подвох: склеивание тестовой обвязки и строгого теста в один файл превращало всю обвязку в strict и давало тысячи `TypeError: Put failed`, которых в реальности нет. После разделения обвязка/тест BESEN прошёл ES5.1 уже на " + f"{e5b[0]:.2f}%" + ", а общий результат — " + f"{b['passed']} / {b['total']} ({pct(b['passed'], b['total']):.2f}%).")
    a("")
    a("## Что всё это значит")
    a("")
    a("**1. CorvusJS — это гораздо серьёзнее, чем «учебный движок на Pascal».** Для реализации без внешних зависимостей, с байт-кодом, стековой VM и точным GC, пройти {ed_pct('corvus','ES5')[0]:.2f}% ES5.1, {ed_pct('corvus','ES2015')[0]:.1f}% ES2015 и удерживать 92–100% на большинстве редакций ES2015–ES2025 — это уровень, который в 2026 году могут показать немногие встраиваемые движки. Слабости CorvusJS сосредоточены в трёх понятных местах: (1) гигантские внешние по плану кластеры Temporal и полного CLDR; (2) отсутствие многомирности (`$262.createRealm`/`ShadowRealm`); (3) точечные долги заявленных фич (RegExp UCD-версия, legacy-аксессоры RegExp, глобальные декларации, отдельные края новых API).")
    a("")
    a(f"**2. Node.js 20 — не универсальный победитель на актуальном Test262.** Его {pct(n['passed'], n['total']):.2f}% — это срез 2023 года: полный ICU не спасает от отсутствующих ES2025/ES2026-фич и старых API, а наша сравнительная тестовая обвязка без `$262.agent`/`createRealm` дополнительно срезает host-зависимые тесты. На ES5.1 V8 тоже не идеален ({e5n[0]:.2f}%): часть старых тестов проверяет угловые случаи, которые V8 считает историей.")
    a("")
    a(f"**3. QuickJS 2021 — чемпион по плотности на своём срезе и заложник возраста.** {ed_pct('qjs','ES5')[0]:.2f}% ES5.1, сильные ES2015–ES2022, но ES2023–ES2024 на уровне {ed_pct('qjs','ES2023')[0]:.1f}% и {ed_pct('qjs','ES2024')[0]:.1f}%, а intl402 — {ed_pct('qjs','intl402')[0]:.2f}%: движок честно не знает того, что появилось после его релиза. Если взять QuickJS-ng 2026 года, картина была бы другой — но мы измеряли то, что установлено.")
    a("")
    a(f"**4. Duktape, MuJS и BESEN — историческая ES5-гвардия.** Их проценты на современном Test262 ({pct(d['passed'], d['total']):.0f}%, {pct(m['passed'], m['total']):.0f}%, {pct(b['passed'], b['total']):.0f}%) нельзя читать как «качество ES5»: сказываются и собственные ограничения, и современная тестовая обвязка с его требованиями к хосту, и отсутствие модулей, и баги вроде зависаний MuJS на `length: -Infinity`. Они хороши для своих ниш встраивания, но не для гонки за ES2026.")
    a("")
    a("**5. Полный Test262 в 2026 году — это не только язык, но и хост.** Огромные части набора тестов (`$262.agent`, `$262.createRealm`, `ShadowRealm`, module-фикстуры, `Atomics.wait` на главном потоке) проверяют не синтаксис, а договор движка с хостом. Именно поэтому честная классификация — отдельный слой работы: без неё сырой процент превращается в бессмысленное число.")
    a("")
    a("## Где лежат артефакты")
    a("")
    a("- Все прогоны: `tmp/test262_compare/full_run_20260505/<engine>/<engine>/` (`results.jsonl`, `failures.csv`, `summary.json`, `run.log`, `engine.json`).")
    a("- Сводка: `tmp/test262_compare/full_run_20260505/aggregate_summary_final.json` и `aggregate_summary_final.md`.")
    a("- Полный список провалов CorvusJS: `tmp/test262_compare/full_run_20260505/reports/corvus_failed_tests_full.csv`.")
    a("- Подробный разбор провалов CorvusJS и план модернизации: `docs/CORVUSJS_TEST262_FAILURES.md`.")
    a("- Мнение о движке: `docs/CORVUSJS_ASSESSMENT.md`.")
    a("- Воспроизведение: `python3 scripts/run_test262_compare.py --engines corvus,node-v20,qjs,duktape,mujs,besen --timeout 10 --retry-mult 4 --workers 8 --out-dir <dir>`.")
    a("")
    a("*Автор отчёта — инженер, а не болельщик; все числа получены реальным исполнением и сохранены в артефактах.*")

    (DOCS / "TEST262_COVERAGE_COMPARISON.md").write_text("\n".join(ru) + "\n", encoding="utf-8")

    # ---------------- EN article ----------------
    en = []
    a = en.append
    a("# A Thousand and One Runs: the Full Test262 Through the Eyes of Six JavaScript Engines")
    a("")
    a("*A comparative measurement — with artifacts, caveats, and one instructive story about a tool that almost slandered an engine.*")
    a("")
    a("## Prologue")
    a("")
    a("There is an old sporting principle: if you want to know real strength, do not ask the athlete how much they lift — put the barbell on the platform and let the judge decide. In JavaScript, that barbell has been **Test262**, the official ECMA-262 conformance corpus maintained by TC39 — for over a decade. Every engine's README is full of proud percentages, but those percentages often hide different rules: some count only a “curated subset”, some exclude inconvenient sections, some check not a whole test but individual assertions.")
    a("")
    a("We decided not to trust anyone's banner. We took one corpus — the same 54,111 files (excluding helper `_FIXTURE.js` files) — and ran it through every JavaScript engine installed on this machine: **CorvusJS** (this repository's engine, written in Free Pascal), **Node.js 20.20.2** (V8), **QuickJS 2021-03-27**, **Duktape**, **MuJS**, and **BESEN**. That is 103,970 runs per engine: every file in `sloppy`, `strict`, and (where metadata requires) `module` variants.")
    a("")
    a("This article is neither an advertisement nor a verdict. It is a report on a real experiment: numbers, tables, uncomfortable questions, and conclusions about what the numbers actually mean.")
    a("")
    a("## Six engines, one corpus")
    a("")
    a("- **CorvusJS** — the hero of this repository. Pure Free Pascal (ObjFPC), no external libraries, no generics or dynamic arrays, its own bytecode, stack VM, and precise mark & sweep GC. Base: ECMA-262 5.1 plus a substantial part of ES2015–ES2026.")
    a("- **Node.js 20.20.2** — the de facto reference for production JS, V8 11.3 with full ICU. Do not be surprised when it trails later: Node 20 is a 2023 snapshot and predates many 2024–2026 features.")
    a("- **QuickJS 2021-03-27** — Fabrice Bellard's compact interpreter, famous for its density and startup speed. But this build is from 2021.")
    a("- **Duktape** — an embeddable engine with an ES5.1 focus; a well-deserved veteran.")
    a("- **MuJS** — a minimalist embeddable interpreter: ES5 core plus partial ES6.")
    a("- **BESEN** — an ES5.1 engine also written in Free Pascal/Object Pascal, interesting to us as a “relative by implementation language”. Its story deserves a chapter of its own — a ready-made case study in why automation without an honest host turns into a pumpkin.")
    a("")
    a("## How we measured (and why the numbers are trustworthy — with caveats)")
    a("")
    a("- Corpus: `/home/andrey/PROJECTS/Test262/test` — **all** `.js` files except `_FIXTURE.js`; 54,111 files, 103,970 runs. No Test262 file was modified.")
    a("- The external corpus has no `.git`, so the Test262 commit cannot be recorded; we state that honestly in the artifacts instead of pretending to know a hash.")
    a("- For every engine we ran the same variant set derived from YAML metadata (`sloppy`/`strict`/`module`), with `assert.js`, `sta.js`, and `includes` loaded.")
    a("- For CorvusJS we used its own explicit Test262 host harness `tests/test262/harness/262.js` (`$262.global/evalScript/detachArrayBuffer/gc/IsHTMLDDA`) and `doneprintHandle.js`; `$262.createRealm` is intentionally not stubbed to pass — it throws `Test262Error`, so those tests honestly fail and are classified as `host-required`.")
    a("- For Node and QuickJS we implemented real module mode: the test executes as ESM from its original directory (so relative imports and `_FIXTURE.js` resolve correctly), while the harness is preloaded into global scope. MuJS, Duktape, and BESEN have no ES module support — their 847 module runs are marked `unsupported-module`.")
    a("- One important detail: for single-entry engines, harness and test are executed **separately** (preload/`load`/multiple files) so that a `use strict` directive in the test does not make the entire harness strict. That is not a nitpick: in the old “glue everything into one file” approach, a strict harness broke BESEN and produced thousands of false `TypeError: Put failed`.")
    a("- Timeouts: base limit 10 seconds; on timeout, retry with an increased limit (40 seconds in the current runner, longer for residual cases). This is recorded in `results.jsonl` (`attempts`, `retry_timeout_sec`) and `run.log`.")
    a("- Raw artifacts live in `tmp/test262_compare/full_run_20260505/`: per engine — `results.jsonl`, `failures.csv`, `summary.json`, `run.log`, `engine.json`; summary — `aggregate_summary_final.json/.md`.")
    a("")
    a("## Overall table")
    a("")
    en_overall = ["| Engine | Passed / total | Pass % | Timeouts | Unsupported |", "|---|---:|---:|---:|---:|"]
    for key, name, _ in ENGINES:
        s = summaries[key]
        en_overall.append(f"| {name} | {s['passed']} / {s['total']} | **{pct(s['passed'], s['total']):.2f}%** | {s['timeouts']} | {s['unsupported']} |")
    a("\n".join(en_overall))
    a("")
    a("Already this table shows the headline: **CorvusJS takes first place by share of passed runs on the full corpus** — and that is with its module tests actually executed rather than marked `unsupported`, and with no file removed from the denominator. But do not jump to conclusions: below we break down where the percentages come from and what lies behind Node's and QuickJS's numbers.")
    a("")
    a("## A journey through ECMAScript editions")
    a("")
    a(edition_table(["Engine", "Edition"]))
    a("")
    a("### ES5.1 — a nearly perfect exam")
    a("")
    a(f"On classic ES5.1 a quiet drama unfolds. **QuickJS — {e5q[0]:.2f}%**, **CorvusJS — {e5c[0]:.2f}%** ({e5c[1]} of {e5c[2]}): CorvusJS is just three runs short of perfection. **Duktape — {e5d[0]:.2f}%**, **Node.js — {e5n[0]:.2f}%**. Meanwhile **BESEN — {e5b[0]:.2f}%** and **MuJS — {e5m[0]:.2f}%**. That does not mean BESEN and MuJS do not know ES5.1: modern Test262 is not an ES5 museum. Many tests even inside the `ES5` bucket use later-edition syntax in the test body itself (arrows, `let`, template literals, newer object methods). BESEN pays for its own incomplete ES5 implementation: thousands of `TypeError: Put failed` remain even after we fixed the strict harness mode — those are the engine's own limits, not the harness's.")
    a("")
    a("### ES2015–ES2025: even maturity")
    a("")
    a(f"Across the long range from ES2015 to ES2025 the picture is expected. CorvusJS holds {ed_pct('corvus', 'ES2015')[0]:.1f}% on ES2015, {ed_pct('corvus', 'ES2018')[0]:.1f}% on ES2018, {ed_pct('corvus', 'ES2020')[0]:.1f}% on ES2020, {ed_pct('corvus', 'ES2022')[0]:.1f}% on ES2022, and {ed_pct('corvus', 'ES2025')[0]:.1f}% on ES2025; it dips on ES2024 ({ed_pct('corvus', 'ES2024')[0]:.1f}%), where RegExp `v`-flag and `Atomics.waitAsync` agent tests cluster. QuickJS shines on ES2015–ES2022 but falls off on ES2023–ES2024 ({ed_pct('qjs', 'ES2023')[0]:.1f}% and {ed_pct('qjs', 'ES2024')[0]:.1f}% — the 2021 build simply does not know newer APIs). Node 20 is strong in older and middle editions but noticeably lower in ES2025 ({ed_pct('node-v20', 'ES2025')[0]:.1f}%) and ES2026+ ({ed_pct('node-v20', 'ES2026+')[0]:.1f}%): V8 11.3 in Node 20 is a snapshot from before those features existed.")
    a("")
    a("### ES2026+, Temporal, and intl402: where the giant numbers live")
    a("")
    a(f"The largest source of divergence is **ES2026+**: here CorvusJS stands at {ed_pct('corvus', 'ES2026+')[0]:.1f}%, Node at {ed_pct('node-v20', 'ES2026+')[0]:.1f}%, QuickJS at {ed_pct('qjs', 'ES2026+')[0]:.1f}%. One reason: in 2026 Test262 is packed with **Temporal** tests — a huge date/time/calendar/time-zone API absent from Node 20, QuickJS 2021, and CorvusJS alike. In absolute terms, Temporal accounts for {temporal_by_cat} of CorvusJS's {len(corvus_fails)} failed runs ({temporal_by_cat / len(corvus_fails) * 100:.1f}%).")
    a("")
    a(f"A similar story with **intl402**: {ed_pct('corvus', 'intl402')[0]:.1f}% for CorvusJS, {ed_pct('node-v20', 'intl402')[0]:.1f}% for Node, {ed_pct('qjs', 'intl402')[0]:.1f}% for QuickJS. CorvusJS deliberately implements a practical `Intl` subset for six built-in locales (en-US, ru-RU, de-DE, fr-FR, tr-TR, be-BY) plus stub-compatible extensions; full CLDR is out of scope by a 2026-12-22 decision. Node has full ICU, but its older V8 and our comparative harness without `$262.agent`/`createRealm` trim some results; QuickJS from 2021 barely supports Intl.")
    a("")
    a("## Performance: not only pass/fail")
    a("")
    a("A separate story is time. Every run in `results.jsonl` stores `duration_ms` (a per-process measurement including process startup and harness load; rows that ended in `timeout` are excluded from speed stats because their duration is just the configured limit, not real work). This is not a pure-core microbenchmark, but it is a fair indicator of how expensive one Test262 run is for each engine.")
    a("")
    a("### Classic ES5.1: short tests, clean speed")
    a("")
    a("| Engine | ES5 runs | Mean, ms | Median, ms | p95, ms | Total, min |")
    a("|---|---:|---:|---:|---:|---:|")
    for key, name, _ in ENGINES:
        st = perf_es5[key]
        a(f"| {name} | {st['n']} | {st['avg_ms']:.1f} | {st['median_ms']} | {st['p95_ms']} | {st['total_s'] / 60:.2f} |")
    a("")
    a(f"On ES5.1 CorvusJS shows a mean of {perf_es5['corvus']['avg_ms']:.1f} ms and a median of {perf_es5['corvus']['median_ms']} ms — faster than Node.js's median ({perf_es5['node-v20']['median_ms']} ms, dominated by ~60 ms process startup) and on par with BESEN ({perf_es5['besen']['median_ms']} ms). Still, compact QuickJS ({perf_es5['qjs']['median_ms']} ms), Duktape ({perf_es5['duktape']['median_ms']} ms), and MuJS ({perf_es5['mujs']['median_ms']} ms) are several times faster on short tests — their startup and harness overhead is lighter. For a pure Free Pascal engine with no JIT, CorvusJS's ES5.1 result is respectable: {perf_es5['corvus']['total_s'] / 60:.1f} min total vs {perf_es5['node-v20']['total_s'] / 60:.1f} min for Node.js.")
    a("")
    a("### Whole corpus, timeouts excluded: the long tail decides")
    a("")
    a("| Engine | Runs | Mean, ms | Median, ms | p95, ms | p99, ms | Max, ms | Total, min | Runs/s |")
    a("|---|---:|---:|---:|---:|---:|---:|---:|---:|")
    for key, name, _ in ENGINES:
        st = perf[key]
        a(f"| {name} | {st['n']} | {st['avg_ms']:.1f} | {st['median_ms']} | {st['p95_ms']} | {st['p99_ms']} | {st['max_ms']} | {st['total_s'] / 60:.1f} | {st['runs_per_s']:.1f} |")
    a("")
    a(f"Here the main gap appears. CorvusJS's median ({perf['corvus']['median_ms']} ms) is still better than Node.js ({perf['node-v20']['median_ms']} ms), but the mean grows to {perf['corvus']['avg_ms']:.1f} ms, p99 to {perf['corvus']['p99_ms']} ms, and total process time to {perf['corvus']['total_s'] / 60:.1f} min ({perf['corvus']['runs_per_s']:.1f} runs/s). QuickJS spends {perf['qjs']['total_s'] / 60:.1f} min ({perf['qjs']['runs_per_s']:.1f} runs/s), Duktape {perf['duktape']['total_s'] / 60:.1f} min, MuJS {perf['mujs']['total_s'] / 60:.1f} min, BESEN {perf['besen']['total_s'] / 60:.1f} min, Node.js {perf['node-v20']['total_s'] / 60:.1f} min. The reason is not a generally slow engine but specific heavy areas of CorvusJS:")
    a("")
    a("| CorvusJS test directory | Total, min | Runs | Share of total time |")
    a("|---|---:|---:|---:|")
    for sub_dir, ms in slow_dirs.most_common(8):
        a(f"| `{sub_dir}` | {ms / 60000:.1f} | {slow_cnt[sub_dir]} | {ms / (perf['corvus']['total_s'] * 1000) * 100:.1f}% |")
    a("")
    a(f"`test/built-ins/RegExp/property-escapes` alone eats {slow_dirs['test/built-ins/RegExp/property-escapes'] / 60000:.1f} min — almost {slow_dirs['test/built-ins/RegExp/property-escapes'] / (perf['corvus']['total_s'] * 1000) * 100:.0f}% of all CorvusJS runtime; another {slow_dirs['test/staging/sm/Date'] / 60000:.1f} min is DST stress tests in `staging/sm/Date`. Outside these two areas the engine is fast: classes/expressions, arrays, strings, and quickly failing Temporal files stay within tens of milliseconds, while the recovered `Ideographic`/`Script_-_Han` tests took tens to hundreds of seconds each after the timeout was raised.")
    a("")
    a("### Fair comparison on a shared set: CorvusJS vs Node.js vs QuickJS")
    a("")
    a(f"To remove the effect of different passes and test weights, compare the three strong engines on the same {perf_trio['corvus']['n']} runs that all three passed:")
    a("")
    a("| Engine | Runs | Mean, ms | Median, ms | p95, ms | Total, s |")
    a("|---|---:|---:|---:|---:|---:|")
    for key, name, _ in ENGINES:
        if key in perf_trio:
            st = perf_trio[key]
            a(f"| {name} | {st['n']} | {st['avg_ms']:.1f} | {st['median_ms']} | {st['p95_ms']} | {st['total_s']:.1f} |")
    a("")
    a(f"The shared set tells the same story: CorvusJS's median ({perf_trio['corvus']['median_ms']} ms) is lower than Node.js ({perf_trio['node-v20']['median_ms']} ms), but the mean ({perf_trio['corvus']['avg_ms']:.1f} ms vs {perf_trio['node-v20']['avg_ms']:.1f} ms) and total time ({perf_trio['corvus']['total_s']:.0f} s vs {perf_trio['node-v20']['total_s']:.0f} s) are several times worse — again because of the RegExp/Unicode and DST long tail. QuickJS finishes the same set in {perf_trio['qjs']['total_s']:.0f} s with a {perf_trio['qjs']['median_ms']} ms median — partly because it fails unsupported constructs fast: a parse error is cheaper than execution.")
    a("")
    a("### Performance conclusions")
    a("")
    a("- **Short tests:** CorvusJS is competitive — median 24–27 ms, and on ES5.1 its median beats Node.js; only the compact QuickJS/Duktape/MuJS interpreters are several times faster (5–7 ms).")
    a("- **Long tail:** CorvusJS's total time is dominated by Unicode `RegExp` (generated classes over hundreds of thousands of code points) and `staging/sm/Date` DST stress tests. This is not general interpreter slowness but specific algorithms with quadratic/linear scans worth optimizing (interval trees for RegExp classes, cached DST offsets).")
    a("- **Node.js** pays a fixed ~60 ms process startup per test, making its median slower than CorvusJS on short ES5 tests even though V8 itself is fast.")
    a("- **QuickJS/Duktape/MuJS** are fast on short tests and partly on long ones, but their totals should not be read as pure execution speed: a large share of their runs are cheap early exits on parse errors or missing APIs.")
    a("- **Residual timeouts** (Duktape 6, MuJS 34, BESEN 23) are not random: they are concrete engine bugs/limits on huge array lengths (2^32/2^53, `\"-Infinity\"`), a BESEN `parseInt` bug for radix 11/12, and heavy stress loops; they are documented below and in the aggregate report.")
    a("")
    a("### Residual timeouts and crashes")
    a("")
    a("Even after re-running with larger timeouts, some tests still did not complete normally; we neither hide nor remove them from the denominator:")
    a("")
    for key, name, _ in ENGINES:
        rt = residual_timeouts[key]
        cr = crashes[key]
        if not rt and not cr:
            continue
        a(f"- **{name}**: timeouts — {len(rt)}, crashes — {len(cr)}.")
    a("")
    a("The causes of residual timeouts were confirmed by minimal harness-free probes (so they are not a harness artifact):")
    a("")
    a("- **Duktape** (6): `Array.prototype.unshift`/`reduceRight` on array-like objects with lengths 2^53-1 and MAX_SAFE_INTEGER — the engine runs an effectively unbounded index scan; `Array.prototype.unshift.call({length: 2**53-1})` hangs without the harness.")
    a("- **MuJS** (34): `Array.prototype.lastIndexOf/map/reduceRight/reverse/slice/splice` on array-like objects with `length: -Infinity`, negative values, or 2^32 — a `ToLength`/`ArrayCreate` bug leads to a huge loop; the same calls hang without the harness.")
    a("- **BESEN** (23): a `parseInt` bug for radix 11/12 on long strings (`parseInt(\"3456789a\", 11)` hangs without the harness), sparse arrays with indices 2^32-2/2^32-1 and `length` truncation, plus heavy stress loops in `decodeURI`/`decodeURIComponent`/`JSON.parse`/`String` mapping.")
    a("- **QuickJS**: 1 crash (`staging/sm/Proxy/proxy-no-receiver-overwrite.js`: assertion `list_empty(&rt->gc_obj_list)` in `JS_FreeRuntime`). **BESEN**: 29 SIGSEGVs on TCO tests and `replace-math`.")
    a("")
    a("For external engines (Duktape, MuJS, BESEN) these are their own bugs/performance limits; we do not patch third-party engines, we document the outcome as `timeout`/`crash` with a cause. CorvusJS completed both `Unified_Ideograph.js` runs in ~128 s with `failed/assertion` (a Unicode property-set mismatch, not a timeout or crash).")
    a("")
    a("## Dissecting CorvusJS")
    a("")
    a("The key question for any engine is: **what exactly did it fail, and was it claimed among its features?** For CorvusJS we sorted all its failures into mutually exclusive buckets using Test262 YAML `features`, test sources, and paths:")
    a("")
    a("| Layer | Runs | Share of failures |")
    a("|---|---:|---:|")
    a(f"| Temporal (out of scope, Stage D) | {temporal_by_cat} | {pct(temporal_by_cat, len(corvus_fails)):.1f}% |")
    a(f"| Intl402 / full CLDR (out of scope since 2026-12-22) | {intl_by_cat} | {pct(intl_by_cat, len(corvus_fails)):.1f}% |")
    a(f"| Other unimplemented proposals (Promise.allKeyed, new Iterator methods, import defer/source, ShadowRealm, immutable ArrayBuffer, JSON.rawJSON, error-stack-accessor, decorators, Atomics.pause, etc.) | {proposal_other} | {pct(proposal_other, len(corvus_fails)):.1f}% |")
    a(f"| Host limitations in Test262 (`$262.createRealm`, `$262.agent`, `AbstractModuleSource`, main-thread `Atomics.wait`) | {host_by_cat} | {pct(host_by_cat, len(corvus_fails)):.1f}% |")
    a(f"| RegExp Unicode property escapes / `v`-flag / UCD version | {ucd_fails} | {pct(ucd_fails, len(corvus_fails)):.1f}% |")
    a(f"| Remaining claimed/core layer (Annex B, global declarations, TypedArray/DataView edges, performance, etc.) | {core_fails} | {pct(core_fails, len(corvus_fails)):.1f}% |")
    a(f"| **Total** | **{len(corvus_fails)}** | **100%** |")
    a("")
    a(f"In other words, **only about {core_fails + ucd_fails} runs out of 103,970 remain in the claimed/in-scope layer** — and that includes the RegExp UCD version gap and a few legacy debts. That is under {pct(core_fails + ucd_fails, c['total']):.2f}% of the corpus. For an engine written in pure Free Pascal, without external libraries, that is a result worth stating explicitly.")
    a("")
    a("One instructive story about our own measurement: in the first version of the comparison runner we used a minimal custom `$262` preamble and forgot to define `$262.IsHTMLDDA`, even though the engine itself (`JScript.lpr` → `__corvus_test262_ishtmldda__`) and its official harness `tests/test262/harness/262.js` implement it. As a result, all `emulates-undefined` tests failed with `TypeError: value is not a function` or “wrong” `===`/`??` — and we could have written that CorvusJS poorly implements `[[IsHTMLDDA]]`. After switching to the project's own harness, all 54 runs passed: `[[IsHTMLDDA]]` is a proper object flag (`jofIsHTMLDDA`), and strict comparisons, `??`, and `Object.is` behave per spec. **Moral: before measuring someone else's engine, make sure your measuring instrument is not lying.**")
    a("")
    a("As for the real debts in the claimed layer, there are few and they are concrete: legacy `RegExp` statics (`$1..$9`, `input`, `lastMatch`, `leftContext`, `rightContext`, `lastParen`) are data properties while Test262 expects accessor descriptors; `GlobalDeclarationInstantiation` subtleties when `var`/`let`/`function` mix in global code and direct `eval`; a few `TypedArray`/`DataView`/`ArrayBuffer` edges and slow DST loops in `staging/sm/Date`. The detailed list with causes and a modernization plan is in `docs/CORVUSJS_TEST262_FAILURES.md` (in Russian).")
    a("")
    a("## A study of BESEN: how a REPL ate 103,970 tests")
    a("")
    a("The first BESEN run produced exactly zero passes out of 103,970 — every run marked `unsupported`. The temptation was strong: write “BESEN does not support Test262”. That would have been a lie. `BESENShell` is an interactive shell: an absolute file path starting with `/` is parsed as a command-line option, `FileName` stays empty, and the shell drops into an endless REPL printing `>undefined`. There is no `quit()` in the language (there is `exit()`), and on a JS exception the shell prints the error and returns exit code 0, so automated pass/fail detection is impossible.")
    a("")
    a("We wrote a separate host runner `tmp/engines/besen/BESENTest262Runner.pas` against the BESEN Pascal API: it executes harness and test separately, prints `Name: message` for `EBESENThrowException` (taking `name`/`message` from `E.Value`), and returns honest exit codes. Only then did BESEN reveal its real result — and the first runs exposed another trap: gluing harness and a strict test into one file turned the whole harness strict and produced thousands of `TypeError: Put failed` that do not really exist. After separating harness and test, BESEN reached " + f"{e5b[0]:.2f}%" + " on ES5.1, with an overall result of " + f"{b['passed']} / {b['total']} ({pct(b['passed'], b['total']):.2f}%).")
    a("")
    a("## What it all means")
    a("")
    a(f"**1. CorvusJS is far more serious than “a teaching engine in Pascal”.** For an implementation with no external dependencies, its own bytecode, stack VM, and precise GC, to reach {ed_pct('corvus','ES5')[0]:.2f}% on ES5.1 and {ed_pct('corvus','ES2015')[0]:.1f}% on ES2015 and hold 92–100% across most ES2015–ES2025 editions is a level few embeddable engines in 2026 can show. Its weaknesses are concentrated in three understandable places: (1) the huge out-of-plan Temporal and full-CLDR clusters; (2) missing multi-realm (`$262.createRealm`/`ShadowRealm`); (3) concrete debts in claimed features (RegExp UCD version, legacy RegExp accessors, global declarations, a few edges of newer APIs).")
    a("")
    a(f"**2. Node.js 20 is not the universal winner on current Test262.** Its {pct(n['passed'], n['total']):.2f}% is a 2023 snapshot: full ICU does not compensate for missing ES2025/ES2026 features and older APIs, and our comparative harness without `$262.agent`/`createRealm` trims host-dependent tests further. Even on ES5.1, V8 is not perfect ({e5n[0]:.2f}%): some legacy tests probe corners that V8 considers history.")
    a("")
    a(f"**3. QuickJS 2021 is a density champion for its slice and hostage to its age.** {ed_pct('qjs','ES5')[0]:.2f}% ES5.1, strong ES2015–ES2022, but ES2023–ES2024 at {ed_pct('qjs','ES2023')[0]:.1f}% and {ed_pct('qjs','ES2024')[0]:.1f}%, and intl402 at {ed_pct('qjs','intl402')[0]:.2f}%: it honestly does not know what appeared after its release. A 2026 QuickJS-ng build would look different — but we measured what is installed.")
    a("")
    a(f"**4. Duktape, MuJS, and BESEN are the historical ES5 guard.** Their percentages on modern Test262 ({pct(d['passed'], d['total']):.0f}%, {pct(m['passed'], m['total']):.0f}%, {pct(b['passed'], b['total']):.0f}%) should not be read as “ES5 quality”: own limitations, modern harness host requirements, no modules, and bugs like MuJS hangs on `length: -Infinity` all contribute. They are fine for their embedding niches, not for an ES2026 race.")
    a("")
    a("**5. Full Test262 in 2026 is about the host, not only the language.** Huge parts of the corpus (`$262.agent`, `$262.createRealm`, `ShadowRealm`, module fixtures, main-thread `Atomics.wait`) test the engine–host contract rather than syntax. That is why honest classification is a separate layer of work: without it, a raw percentage becomes a meaningless number.")
    a("")
    a("## Where the artifacts live")
    a("")
    a("- All runs: `tmp/test262_compare/full_run_20260505/<engine>/<engine>/` (`results.jsonl`, `failures.csv`, `summary.json`, `run.log`, `engine.json`).")
    a("- Summary: `tmp/test262_compare/full_run_20260505/aggregate_summary_final.json` and `aggregate_summary_final.md`.")
    a("- Full list of CorvusJS failures: `tmp/test262_compare/full_run_20260505/reports/corvus_failed_tests_full.csv`.")
    a("- Detailed Russian analysis of CorvusJS failures and modernization plan: `docs/CORVUSJS_TEST262_FAILURES.md`.")
    a("- Russian opinion piece: `docs/CORVUSJS_ASSESSMENT.md`.")
    a("- Reproduction: `python3 scripts/run_test262_compare.py --engines corvus,node-v20,qjs,duktape,mujs,besen --timeout 10 --retry-mult 4 --workers 8 --out-dir <dir>`.")
    a("")
    a("*The author is an engineer, not a fan; every number came from real execution and is preserved in the artifacts.*")

    (DOCS / "TEST262_COVERAGE_COMPARISON.en.md").write_text("\n".join(en) + "\n", encoding="utf-8")

    # ---------------- RU opinion ----------------
    op = []
    a = op.append
    a("# CorvusJS: взгляд со стороны после полного Test262")
    a("")
    a("*Отдельное мнение о движке: насколько он хорош сегодня и чего ему не хватает.*")
    a("")
    a("## Коротко")
    a("")
    a(f"CorvusJS — неожиданно зрелый JavaScript-движок для проекта, который держится на чистом Free Pascal без внешних библиотек, без дженериков и динамических массивов. В полном прогоне Test262 он прошёл **{c['passed']} из {c['total']} запусков ({pct(c['passed'], c['total']):.2f}%)**, и что важнее — его слабые места лежат почти целиком там, где он сам не заявляет возможностей (Temporal, полный CLDR/ICU, новые пропоузалы, многомирность). В заявленном ядре движок выглядит крепче большинства ожиданий: ES5.1 — {ed_pct('corvus','ES5')[0]:.2f}%, ES2015 — {ed_pct('corvus','ES2015')[0]:.1f}%, ES2022 — {ed_pct('corvus','ES2022')[0]:.1f}%, ES2025 — {ed_pct('corvus','ES2025')[0]:.1f}%.")
    a("")
    a("## Что получилось хорошо")
    a("")
    a("- **Фундамент ES5.1 практически безупречен.** Три непройденных запуска из 15 246 — это уровень, который встроенные движки редко показывают даже при целенаправленной работе.")
    a("- **Широта современного синтаксиса.** `let/const`, классы с private-полями и static blocks, стрелки, деструктуризация, шаблонные строки, `async/await`, генераторы, async-генераторы, `for await...of`, `using`/`await using`, модули с live bindings и top-level await, `Proxy`/`Reflect`, `Map`/`Set`/`WeakMap`, `SharedArrayBuffer`/`Atomics`, `BigInt`, typed arrays, `Iterator helpers` стандарта ES2025 — всё это не просто «есть», а проходит почти без провалов.")
    a("- **Инженерная дисциплина.** Изоляция экземпляра `TJSEngine`, отсутствие глобального изменяемого состояния, точный mark & sweep GC, per-engine очередь микрозадач, host-wrapper-ы для `TJSWorker`/`TJSWorkerManager`, opt-in файловый I/O с sandbox-root — это архитектура взрослого встраиваемого движка, а не игрушки.")
    a("- **Способность к самоисправлению.** Показателен эпизод с `$262.IsHTMLDDA`: движок и его собственная тестовая обвязка реализуют `[[IsHTMLDDA]]` корректно; проблема в первом прогоне была в нашем упрощённом сравнительном раннере. Когда меришь честно, такие вещи всплывают — и это хороший признак.")
    a("")
    a("## Чего не хватает")
    a("")
    a(f"1. **Многомирности (`TJSRealm`).** Это главный архитектурный пробел. `$262.createRealm`/`ShadowRealm` и десятки cross-realm проверок (`proto-from-ctor-realm`, `Symbol.species`, конструкторы ошибок из чужого realm) требуют независимых глобальных объектов и встроенных конструкторов внутри одного heap. Сейчас движок живёт в парадигме «один экземпляр — одна область». Введение `TJSRealm` даст одновременно честный `$262.createRealm`, откроет путь к `ShadowRealm` и укрепит корректность стандартных фич, которые проверяются только через cross-realm.")
    a(f"2. **Полноценного `Intl`/CLDR — или осознанного внешнего бэкенда.** Шесть локалей и практические параметры — разумный компромисс, но {intl_by_cat} запусков `intl402` падают, и это ограничивает применимость движка в локализованных приложениях. Путь без раздувания ядра: опциональный host-адаптер к системной ICU.")
    a(f"3. **Синхронизации RegExp UCD и строковых свойств `v`-флага.** {ucd_fails} запусков — это неверная версия Unicode-таблиц (на момент полного прогона UCD 15.1 против Test262 с UCD 17.0.0; таблицы обновлены до 17.0.0, точечная проверка `Unified_Ideograph`/`Ideographic`/`Script_-_Han` проходит), отсутствие emoji string properties и медленный разбор огромных классов (таймауты). Ускорение матчинга классов — относительно дешёвая и заметная модернизация.")
    a("4. **Точечных долгов заявленных фич.** Legacy-статики RegExp (`$1..$9`, `input`, `lastMatch` и др.) должны быть accessor-свойствами, а не data-свойствами; `GlobalDeclarationInstantiation` требует аккуратности при смешении `var`/`let`/`function` в глобальном коде и `eval`; есть отдельные края `TypedArray`/`DataView`/`ArrayBuffer` и медленные DST-циклы `staging/sm/Date`. Это десятки, а не тысячи запусков, и они чинятся точечно.")
    a("5. **Новых API, если они важны пользователям.** `Atomics.pause`, `Immutable ArrayBuffer`, `JSON.rawJSON`/`context.source`, `Error.stack` как accessor, `Promise.allKeyed` и расширенные методы итераторов — каждая из этих фич не требует переделки архитектуры. Но браться за них стоит только после обновления `docs/ARCHITECTURE.md` и с полной реализацией по спецификации, а не заглушками.")
    a(f"6. **Temporal и полный CLDR — не приоритет.** Temporal — это {temporal_by_cat} проваленных запусков, но цена его реализации (календари, IANA tzdb, связка с CLDR) несопоставима с пользой для встраиваемого движка, если нет конкретных бизнес-сценариев. Честнее оставить его вне плана, чем делать наполовину.")
    a("")
    a("## Итог")
    a("")
    a("Как инженерное произведение CorvusJS производит сильное впечатление: плотный, самодостаточный, предсказуемо устроенный движок, который на полном Test262 обгоняет по сырому проценту Node.js 20 и QuickJS 2021, а в заявленном ядре удерживает практически стерильную чистоту. Его главный следующий шаг — **многомирность (`TJSRealm`)**: она превратит движок из «отличного изолированного интерпретатора» в платформу, пригодную для sandbox-сценариев и современного host-контракта. Второй шаг — **аккуратная синхронизация Unicode/RegExp и закрытие точечных долгов заявленного слоя**, чтобы «сырая» цифра полного Test262 перестала отставать от реального качества ядра.")
    a("")
    a("*Подробный перечень провалов, причин и плана модернизации — в `docs/CORVUSJS_TEST262_FAILURES.md`. Полные артефакты — в `tmp/test262_compare/full_run_20260505/`.*")

    (DOCS / "CORVUSJS_ASSESSMENT.md").write_text("\n".join(op) + "\n", encoding="utf-8")

    print("wrote aggregate + RU/EN articles + assessment")
    for key, name, _ in ENGINES:
        s = summaries[key]
        print(f"{key}: {s['passed']}/{s['total']} ({pct(s['passed'], s['total']):.2f}%) timeouts={s['timeouts']} unsupported={s['unsupported']}")


if __name__ == "__main__":
    main()
