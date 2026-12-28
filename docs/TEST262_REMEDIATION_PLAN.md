# TEST262_REMEDIATION_PLAN — план устранения ошибок по итогам аудита Фазы 1

> **Исторический план (2026-12-24).** Документ сохранён как история remediation
> и исходный чек-лист; актуальный статус — `docs/ARCHITECTURE.md` §24.10 и
> `bugs/rep51.txt`. Итог на 2026-12-28 (rep51, полный Test262
> `--include-all --timeout 300 --jobs 16`, Test262 commit
> `e4a5a93b463b02653ce963c58c9fabbfaec528d3`, FPC 3.2.2): **86 165 passed /
> 17 587 failed / 103 752 run (83.049%)**, timeout 0, crash 0, parse-error
> 581, 294 fixture исключены; 0 регрессий к baseline rep48. `$262.IsHTMLDDA`
> реализован в rep50 (84/84 runs); `$262.createRealm` (446 runs / 284 файла)
> остаётся `manual_review` и запланирован отдельной multi-realm сессией;
> out-of-scope/accepted debt не входят в in-scope долг. Артефакты —
> `tmp/repro/full_after_scope.*`.

- **Дата:** 2026-12-24
- **Commit Test262:** `e4a5a93b463b02653ce963c58c9fabbfaec528d3` (`/home/andrey/PROJECTS/Test262`, `dirty=False`)
- **Версия FPC:** `3.2.2`
- **ОС:** `Linux 6.8.0-155-generic x86_64 GNU/Linux` (Ubuntu, glibc 2.39, Python 3.12.3, PyYAML 6.0.1)
- **Исходные документы:** `bugs/TEST262_AUDIT_FINDINGS.md` (`F-01`…`F-36`, полные разбивки, «Что нельзя утверждать», «Прочее»), `bugs/Errors2.md` (13 `failure_buckets`, 8500 упавших прогонов, 100 `fail_samples`, 248 записей `tmp/full_test_fail.tsv`, 134 из `tmp/ft.jsonl`, 34 `smoke-regexp-modifiers`, 32 `smoke-flag-module`), `bugs/Report2.md`, `bugs/Context2.md`, `bugs/stage1.md`.
- **Статус (2026-12-24):** `R-03`, `R-08`, `R-01`, `R-02` закрыты; по `R-07` закрыт крупнейший actionable кластер `RangeError: regular expression too complex` (588 runs / 294 файла → 0, линейный fast-path простых квантификаторов в R-1a) и actionable UCD aliases `Bidi_M`/`Bidi_Mirrored`/`CWKCF` (перегенерирован `jsunicode.pas`, parse-error feature 80→76); закрыт `R-07/global-lexical-env` (364 файла / 728 runs ReferenceError из harness-include → 632 passed, 96 failed; class 654→652, resizable-arraybuffer 384→26, regexp-unicode-property-escapes known 688→568); триаж class уточнён: после выноса 52 cross-feature runs (26 файлов) class = 602 runs/301 файл, derived-constructor = 400 runs/200 файлов (Iterator constructible, не TJSProxy.DefaultValue; исправлено: 248 passed, 152 known-failure, 0 timeout после cache-next фикса) + 2 runs superCallOrder (отдельный корень), resizable-arraybuffer = 374 cross-cluster ctors/floatCtors + 10 actionable (+72 immutable excluded); `R-01`/`R-02` проверены точечным перегоном 51 файла (0 `crash`, 7/7 файлов R-02 / 14/14 запусков прошли), полный Test262 всех фич не запускался. Порядок работ отклонён от плана: `R-03`/`R-08` выполнены до полного прогона этапа 4; финальный полный прогон остаётся этапом 5. Часть инфраструктуры изменена ещё в прерванной Фазе 2 (`tests/test262/run_full.py`, `JScript.lpr`, `JScript`, `src/jscore.pas`, `src/jsengine.pas`) — см. `bugs/Context2.md` §4 и `bugs/TEST262_AUDIT_FINDINGS.md` F-35/F-36.

## 1. Принципы

1. **Не изменять файлы Test262** (`/home/andrey/PROJECTS/Test262`, включая `test/`, `harness/`, YAML-метаданные).
2. **Не ослаблять `$262`-harness**: `$262.evalScript` реально исполняет код, `$DONE` вызывается тестом, `assert*` проверяют по спеке; заглушки `$262.agent`, `$262.createRealm`, `$262.AbstractModuleSource` запрещены; `$262.IsHTMLDDA` реализован в rep50/rep51 (84/84 runs).
3. **При падении Test262 исправляется движок**, а не тест, метаданные или harness. Подгонка кода/теста под результат прогона запрещена; ищется общая причина.
4. **Не генерировать отчёт о соответствии без полного комплекта артефактов** (`results-full.jsonl`, `excluded-full.csv`, `failures-full.csv`, `run-full.log` с commit Test262, версией FPC, ОС, командой, временем начала/окончания, итоговым SUMMARY).
5. **Не смешивать категории**: `host-required`, `harness-limitation`, `feature-not-implemented`, `known-failure`, `overclaim`, `fixture`, `parse-error`, `timeout`, `crash` — различать по определениям `AGENTS.md`. Заявленную в README/ARCHITECTURE как implemented фичу нельзя исключать как `feature-not-implemented` (`known-failure` или реальный фикс).
6. **Не сокращать корпус «для скорости»**, не выдавать куррируемый срез за полный Test262, не заменять полные артефакты частичными `tmp/*` и `smoke-*`.
7. **Красный тест — немедленный блокер**: падения не переносятся «на потом» и не скрываются за skip/known-failure без устранения причины; временное исключение допустимо только для внешне заблокированного теста с фиксацией в `docs/ARCHITECTURE.md`.

### Исходная база ошибок (из `bugs/Errors2.md` §1, `bugs/TEST262_AUDIT_FINDINGS.md` §«Классификация исключений»)

| Группа | Прогонов | Категория | Источник |
|---|---:|---|---|
| `assertion` | 3657 | `known-failure` | `Errors2.md:25` |
| `runtime` | 2232 | `known-failure` | `Errors2.md:26` |
| `negative-wrong-type:SyntaxError` | 1704 | `known-failure` | `Errors2.md:27` |
| `parse/compile` | 402 | `parse-error` | `Errors2.md:28` |
| `async-failure` | 235 | `known-failure` | `Errors2.md:29` |
| `timeout` | 118 | `timeout` | `Errors2.md:30` |
| `process:Error: Access violation` | 68 | `crash` | `Errors2.md:31` |
| `async-incomplete` | 34 | `known-failure` | `Errors2.md:32` |
| `process:Error: Invalid date/timestamp : "65535-..."` | 14 | process-error | `Errors2.md:33` |
| `process:exit -11` | 14 | `crash` | `Errors2.md:34` |
| `negative-wrong-type:Test262Error` / `negative-expected-error` / `negative-wrong-type:EvalError` | 10 / 9 / 3 | `known-failure` | `Errors2.md:35-37` |
| **Итого упавших прогонов** | **8500** | из них `crash` 82, `timeout` 118, `parse-error` 402, расчётно `known-failure` 7898 | `Errors2.md:39`, `FINDINGS.md:232` |

Исключения исторического прогона: `host-required` 441, `harness-limitation` 1435, `feature-not-implemented` 9346, `fixture` 294 (сумма 11516) — `FINDINGS.md:236-248`.

## 2. Задачи

### P0 — краши и process-level сбои

| ID | Приоритет | Ошибка (F-ID / источник) | Что сделать | Затрагиваемые файлы | Критерий готовности | Риск |
|---|---|---|---|---|---|---|
| **R-01** | P0 | 82 краша: `process:Error: Access violation` (68) + `process:exit -11` (14); пофайлового списка и репро нет (`F-26`, `Errors2.md:39,618`, `FINDINGS.md:246,258`) | Завершить полный прогон с инкрементальной записью `failures-full.csv`/`results-full.jsonl`; извлечь все строки с `crash`, сгруппировать по файлам/вариантам; для каждого кластера построить минимальный репро (один тест + harness без лишних include); локализовать причину в GC/арене/стеке VM/нативных вызовах и исправить в движке; добавить регрессионные `.js`-кейсы в `tests/cases/`; повторно прогнать затронутые файлы и полный прогон | `tests/test262/run_full.py`, `src/jsengine.pas`, `src/jscore.pas`, `src/jsvm.pas`, `src/jsheap.pas` (по факту локализации), `tests/cases/*` | В финальном `report-full.json` `failure_buckets` не содержит `Access violation` и `process:exit -11`; `failures-full.csv` не содержит строк с `category=crash`; для каждого устранённого кластера есть репро и регрессионный тест в `tests/cases/`; команда проверки: `python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 --jobs 8 --timeout 10` + `rg ',crash,' tests/test262/artifacts/failures-full.csv` (0 совпадений) | Высокий: краши могут быть следствием порчи памяти/GC; возможны каскадные падения в смежных подсистемах |
| **R-02** | P0 | 14 process-ошибок `process:Error: Invalid date/timestamp : "65535-65535-65535 65535:65535:65535.000"` (`F-29`, `Errors2.md:33`, `FINDINGS.md:261`) | Получить список 14 файлов из `failures-full.csv`, построить минимальный репро; проверить код форматирования/валидации даты (FPC `SysUtils`/`jsdate.pas`) и обработку невалидных/переполненных временных значений в движке и CLI; исправить причину, добавить регрессию | `src/jsdate.pas`, `JScript.lpr`, `tests/cases/` | В финальном `failure_buckets` нет записи `Invalid date/timestamp`; репро проходит без process-error; регрессионный тест в `tests/cases/` зелёный | Средний: может быть связано с некорректной арифметикой Date и требовать правки `TimeClip` |

### P1 — overclaim, артефакты, отчётность и массовые failure-кластеры

| ID | Приоритет | Ошибка (F-ID / источник) | Что сделать | Затрагиваемые файлы | Критерий готовности | Риск |
|---|---|---|---|---|---|---|
| **R-03** | P1 | Overclaim/классификация `feature:regexp-modifiers`: 230 файлов исключены как `feature-not-implemented`, хотя inline modifiers заявлены implemented (`F-01`, `stage1.md:9`, `Report2.md:38`); smoke-прогон 100 файлов: 34 падения (`Errors2.md:538-575`) | `regexp-modifiers` уже добавлен в `SUPPORTED_FEATURES` `run_full.py`; исправить движок по 17 уникальным падениям smoke: early-errors дубликатов/смешанных `+`/`-` (`(?ii:a)`, `(?imsi:a)`, `(?i-i:a)`, `(?s-s:a)`, `(?-:a)`, `(?-ii:a)`, `(?-imsi:a)`); изоляцию модификаторов от внешних флагов (`changing-*-flag-does-not-affect-*-modifier`); влияние `i` на `\b`, `\B`, `\w`, `\W` с `ſ` (`add/remove-ignoreCase-affects-*`). Добавить регрессии. Если какая-то часть окажется вне реализуемого подмножества — явно уточнить статус в README/ARCHITECTURE **до** классификации как `feature-not-implemented` | `src/jsregex.pas`, `src/jsunicode.pas`, `tests/cases/regexp_*`, `docs/ARCHITECTURE.md`, `README.md` | `--feature regexp-modifiers` на всём корпусе (230 файлов) даёт 0 `feature-not-implemented` и 0 `known-failure`/`parse-error`; либо всеremaining исключения явно описаны в out-of-scope; `report-full.json` не содержит `regexp-modifiers` в `feature_not_implemented`. Команда: `python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 --feature regexp-modifiers --jobs 8` | Средний: правки парсера/компилятора RegExp затрагивают `u`/`v` и有无 backref-путей (R-1a/R-1b) |
| **R-04** | P1 | Неполные/отсутствующие артефакты и ключи отчёта (`F-21`, `F-22`, `F-23`, `F-24`, `F-25`, `F-33`, `F-34`, `F-35`; `FINDINGS.md:55-82`) | Довести `run_full.py` до инкрементальной записи `results-full.jsonl`, `excluded-full.csv`, `failures-full.csv` (запись по мере выполнения, не только в конце); генерировать `report-full.json` со всеми обещанными ключами (`exclusion_categories`, `exclusion_details`, `feature_not_implemented`, `known_failure_by_feature`, `run_categories`, `known_failure_base_no_feature`, `environment` с commit/FPC/ОС/Python, `command`, `started_at`, `finished_at`, `duration_seconds`, `fixtures`, `total_expected_runs`, `excluded_expected_runs`, `artifacts`); привести `fail_samples` к схеме `path/run/status/error_type/error_message/category`; устранить дублирование/противоречие `tests/test262/report-full.json` + `run-full.log` + `artifacts/run-full.log`; выполнить **полный** прогон без сокращений | `tests/test262/run_full.py`, `tests/test262/artifacts/*`, `tests/test262/report-full.json`, `tests/test262/run-full.log`, `docs/ARCHITECTURE.md` §24.10.7 | Существуют полные `results-full.jsonl` (по строке на каждый из `runs` прогонов), `excluded-full.csv` (все `excluded_files` строк, `path/reason/category`), `failures-full.csv` (все падения с `repro_hint`), `run-full.log` с START/END/commit/FPC/ОС/командой/SUMMARY; `report-full.json` содержит все перечисленные ключи и `test262.commit`; арифметика сходится: `selected + excluded = total`, `passed + failed = runs`, `runs + excluded_expected_runs = total_expected_runs` | Высокий по времени: ~82–85 тыс. прогонов; требуется доработать инкрементальность во избежание повторного прерывания |
| **R-05** | P1 | 118 `timeout`-прогонов без пофайлового списка (`F-27`, `Errors2.md:30`, `FINDINGS.md:259`) | Из `failures-full.csv` получить полный список timeout-файлов; разделить на (а) легитимно тяжёлые/perf-проблемы движка (RegExp R-1, большие циклы), (б) зависания/бесконечные циклы из-за семантических багов; для каждой группы построить репро, измерить время, исправить движок или (только для внешне заблокированных) зафиксировать причину в `docs/ARCHITECTURE.md` | `failures-full.csv`, `src/jsregex.pas`, `src/jsvm.pas`, `src/jspromise.pas` (по факту), `docs/ARCHITECTURE.md` | Все 118 timeout разобраны пофайлово; число `category=timeout` в финальном отчёте сведено к 0 или каждое оставшееся имеет репро + задокументированную внешнюю причину | Средний: часть timeout может быть следствием неверной семантики async/iterator, а не медленного кода |
| **R-06** | P1 | 402 `parse/compile`-прогона (`F-28`, `Errors2.md:28`) | Получить полный список из `failures-full.csv`; разложить по классам: Annex B HTML-комментарии в `Function` (`Errors2.md:49-58`), escaped-ключевые слова в module goal (`Errors2.md:581-583,608-612`), прочие; исправить парсер/лексер; добавить регрессии | `src/jslexer.pas`, `src/jsparser.pas`, `tests/cases/` | В финальном отчёте `category=parse-error` = 0 для объявленных реализованными фич; все оставшиеся parse-error соответствуют ожидаемым negative-тестам (`negative` metadata) | Средний: правки lexical grammar (Annex B) могут затронуть strict/sloppy различие |
| **R-07** | P1 | Массовые `known-failure` из ` Errors2.md` (Annex B и ES5.1-библиотека) при заявленной «ECMA-262 5.1 полностью»: `RegExp.prototype.compile` (~40 файлов), HTML-методы `String.prototype` anchor/big/blink/bold/fixed/fontcolor/fontsize/italics/link/small/strike/sub/sup и trimLeft/trimRight (~100 файлов), `Date.prototype.getYear/setYear`, `Function` HTML comments, `\c` escape в RegExp, `RegExp.prototype[Symbol.split]` recompile, `escape` symbol (`Errors2.md:45-537`) | Сгруппировать по подсистемам и реализовать/исправить: B.2.5 `RegExp.prototype.compile` (свойства own/length/name, `SyntaxError` при невалидных pattern/flags, `[[OriginalSource]]`/`[[OriginalFlags]]`, `lastIndex`, order-after-compile); B.2.3 HTML-методы `String.prototype` (own `length`/`name`/`prop-desc`, `not-a-constructor`, `toString` ошибок, `trimLeft`/`trimRight` алиасы); B.2.4 `Date.prototype.getYear/setYear` (включая NaN-ветку `setYear`); Annex B `\c` control escapes; `RegExp.prototype[Symbol.split]` перекомпиляция при изменении `Symbol.match`; `escape` `ToString` для Symbol. Порядок внутри задачи — от самого массового кластера к мелким | `src/jsstdlib.pas`, `src/jsbuiltins.pas`, `src/jsregex.pas`, `src/jsdate.pas`, `src/jscore.pas`, `tests/cases/` | По каждому кластеру: 0 `known-failure` на соответствующих путях `annexB/built-ins/` в финальном `failures-full.csv`; добавлены регрессионные тесты; `./tests/run_tests.sh` зелёный | Средний: больший объём изменений в_library, риск регрессий ES5.1 Test262 (8087/8087); проверять `python3 tests/test262/run_es5.py --jobs 8` после каждого кластера |

### P2 — harness-limitation, module-goal и терминология исключений

| ID | Приоритет | Ошибка (F-ID / источник) | Что сделать | Затрагиваемые файлы | Критерий готовности | Риск |
|---|---|---|---|---|---|---|
| **R-08** | P2 | Module-goal / module-feature `harness-limitation`: `flag:module` 843 (832 harness + 11 host), `dynamic-import` 1011 файлов (631 harness, 380 feature-комбинации), `import-attributes` 101, `json-modules` 14, `import.meta` 23, `top-level-await` 277 (`F-02`, `F-03`, `F-06`, `F-07`, `F-08`, `F-31`, `stage1.md:7-12`) | Доработать уже добавленный `--test262-harness-module` в `JScript.lpr` и module-goal путь в `run_full.py`: fixture loader для относительных imports и `*_FIXTURE.js`; escaped-ключевые слова в `import`/`export` (8 файлов smoke, `Errors2.md:581-583,608-612`); name inference для anonymous default export (`*default*` vs `default`, 5 файлов, `Errors2.md:586,603-606`); `import.meta` как ordinary object и `import expression is not allowed in a new callee` (`Errors2.md:587,607`); `dynamic-import/catch/...-eval-script-code-target` async-incomplete/async-failure (16 файлов, `Errors2.md:588-602`). Развести отложенные/неподдерживаемые комбинации (`import-defer`, `source-phase-imports`, `import-text`) как честные `feature-not-implemented` | `JScript.lpr`, `tests/test262/run_full.py`, `tests/test262/harness/262.js`, `src/jsmodules.pas`, `src/jsparser.pas`, `src/jsengine.pas`, `tests/cases/` | `--flag module` и `--feature dynamic-import,import.meta,import-attributes,json-modules,top-level-await` запускаются раннером (не `harness-limitation`), 32 падения smoke-прогона (`Errors2.md:577-612`) устранены; `excluded-full.csv` не содержит этих реализованных фич в `feature-not-implemented`; `modules_test`/`module_cli_test` зелёные | Высокий: module-goal fixture harness — новая инфраструктура; требуется точное сохранение относительных путей (`run_full.py:312-315`) |
| **R-09** | P2 | Терминологическая путаница `host-required` vs `harness-limitation` и расхождение 274 vs 275 / 11 vs 12 (`F-17`, `F-32`, `FINDINGS.md:271-272,286`) | Привести reason-имена `run_full.py` к единому словарю `AGENTS.md`: `host-required` для `$262.agent`, `$262.createRealm`, `$262.AbstractModuleSource` (историческая формулировка включала `$262.IsHTMLDDA`; он реализован в rep50/rep51 и больше не `host-required`); `harness-limitation` только для ограничений раннера (agent флаги, raw+async, module-goal fixtures). По полному `excluded-full.csv` найти 1 расходящийся файл `$262.createRealm/cross-realm` (274 vs 275) и проверить счёт `$262.AbstractModuleSource` (11 vs 12); синхронизировать `ARCHITECTURE.md`/`.en.md` §24.10.7 | `tests/test262/run_full.py`, `docs/ARCHITECTURE.md`, `docs/ARCHITECTURE.en.md`, `excluded-full.csv` | reason-имена `harness:$262.*` отсутствуют в артефактах и документации; `$262.createRealm` и `$262.agent` имеют категорию `host-required`; расхождения объяснены по конкретным файлам в `excluded-full.csv` | Низкий |

### P3 — документационные пробелы и фиксация статуса

| ID | Приоритет | Ошибка (F-ID / источник) | Что сделать | Затрагиваемые файлы | Критерий готовности | Риск |
|---|---|---|---|---|---|---|
| **R-10** | P3 | Документационные пробелы в out-of-scope/accepted debt (`F-04`, `F-05`, `F-09`, `F-10`, `F-11`, `F-12`, `F-13`, `F-14`, `F-15`, `F-18`, `F-19`, `F-20`, `FINDINGS.md:283,286`): `ShadowRealm` (64), `import-text` (6), `import-defer` (148), `arbitrary-module-namespace-names` (16), `export-star-as-namespace-from-module` (4), `await-dictionary` (89), `iterator-chunking` (82), `joint-iteration` (82), `iterator-includes` (44), `iterator-sequencing` (40), `error-stack-accessor` (33), `__getter__`/`__setter__` (27/27), `caller` (23), `json-parse-with-source` (22), `legacy-regexp` (19), `Iterator.prototype.join` (18), `Atomics.pause` (5), `nonextensible-applies-to-private` (3), `Intl.Era-monthcode` (10) | Явно перечислить каждую фичу в разделе out-of-scope/accepted debt `docs/ARCHITECTURE.md` и `README.md`/`README.ru.md` с категорией (`feature-not-implemented` / `host-required` / `harness-limitation`) и числом файлов; для `export-star-as-namespace-from-module` и `arbitrary-module-namespace-names` принять решение: реализовать (тогда снять из исключений) или зафиксировать в out-of-scope | `docs/ARCHITECTURE.md`, `docs/ARCHITECTURE.en.md`, `README.md`, `README.ru.md`, `AGENTS.md` | `rg` по каждой из перечисленных фич находит явный статус в `ARCHITECTURE.md`; в `excluded-full.csv` нет файлов с `feature-not-implemented`, отсутствующих в out-of-scope списке | Низкий |
| **R-11** | P3 | README/Verification и ARCHITECTURE §24.10.7 не описывают `run_full.py`, его артефакты и ограничения полного прогона (`F-30`, `F-31`, `F-33`, `FINDINGS.md:278,279`) | Добавить в `README.md`/`README.ru.md` раздел о полном прогоне: команда, обязательные артефакты, commit Test262/FPC/ОС, явная оговорка, что module-goal/dynamic-import/import-* проверяются только при работающем module harness, а `host-required`/`feature-not-implemented`/`known-failure` исключения перечислены построчно; привести §24.10.7 `ARCHITECTURE.md`/`.en.md` в соответствие с фактической схемой отчёта (убрать обещания несуществующих ключей и имена `harness:$262.*`) | `README.md`, `README.ru.md`, `docs/ARCHITECTURE.md`, `docs/ARCHITECTURE.en.md` | Описание в README совпадает с реальной командой и реальными полями `report-full.json`; «что нельзя утверждать» из `FINDINGS.md:250-267` закрыто или явно перенесено в раздел известных ограничений | Низкий |
| **R-12** | P3 | Несоответствие рабочего дерева и частичных артефактов (`F-35`, `F-36`, `FINDINGS.md:275,282`): `tmp/ft.jsonl` (228), `tmp/ft_ex.csv` (29), `tmp/full_test_excl.tsv` (36), `tmp/full_test_fail.tsv` (249), `tests/test262/artifacts/smoke-*`, оборванный `run-full.log`; правки Фазы 2 в `JScript.lpr`, `src/jscore.pas`, `src/jsengine.pas` | После завершения R-04 пометить исторические/частичные файлы как неавторитетные (переместить в `artifacts/partial/` или явно переименовать, **не удаляя факты**); зафиксировать в `ARCHITECTURE.md` журнал решений по правкам Фазы 2 и по итогам полного прогона; обновить чек-лист этапов | `docs/ARCHITECTURE.md`, `tests/test262/artifacts/`, `tmp/` | Авторитетные артефакты полного прогона лежат отдельно от исторических partial; в `ARCHITECTURE.md` есть запись с датой, commit, FPC, ОС, командой и ссылками на артефакты | Низкий |

### R-07 triage — обновлённая классификация (2026-12-24)

Источник: `tests/test262/artifacts/failures-full.csv` (полный прогон 17:54:50Z,
состояние после R-07 RangeError, до UCD aliases). Список перенесённых
cross-feature runs: `tmp/repro/cross_feature.txt`.

#### class — 602 runs / 301 файл (после выноса cross-feature)

Строгий partition: сумма runs = 602, сумма уникальных файлов по строкам = 301 =
число уникальных файлов кластера; пересечений по файлам нет.

| Подпричина | Runs | Файлов | Классификация | Что делать | Оценка |
|---|---:|---:|---|---|---|
| ContainsArguments в field initializer/direct eval | 120 | 60 | actionable | Parser early error ContainsArguments для class field initializers/eval-контекстов | M |
| Expected TypeError не брошен: evaluation-error/computed names/private brand/accessor | 112 | 56 | actionable | TypeError-проверки class elements/evaluation-error/computed-name/private | M |
| Дубликаты private names/methods | 56 | 28 | actionable | Полная проверка PrivateBoundNames (field/get/set/method/async/gen/static) | M |
| Прочие class syntax early errors (private names whitespace/constructor, object private) | 48 | 24 | actionable | Ранние ошибки privatename и private-name в object method definitions внутри class | S–M |
| Special/static method name early errors | 44 | 22 | actionable | Parser early errors constructor/static prototype/async/gen/get/set | S–M |
| Property order / own keys / descriptors (class elements) | 40 | 20 | actionable | Порядок/дескрипторы class elements, Proxy/private own keys, Symbol own | M |
| Escaped keywords/ASI class elements | 32 | 16 | actionable | Parser escaped-keyword и ASI в class elements | S–M |
| Expected SyntaxError не брошен (direct eval/arguments) | 24 | 12 | actionable | Parser early-error для direct eval/arguments в class fields/arrow-body | S–M |
| Private token escapes (# с escape) | 20 | 10 | actionable | Lexer/parser запрет escaped private-name токенов | S |
| Static private method/constructor name early errors | 20 | 10 | actionable | Parser early errors для static private method/constructor | S |
| Invalid identifier escapes / ZWJ / ZWNJ | 16 | 8 | actionable | Lexer/parser валидация identifier escapes, ZWJ/ZWNJ | S |
| Expected Test262Error не брошен (computed-name coercion) | 14 | 7 | actionable | Проброс ошибок ToPrimitive/ToString/ValueOf для computed names | S |
| ASI class fields / same-line fields | 12 | 6 | actionable | Parser ASI-правила class fields | S |
| Прочие class assertion semantics (super null-proto/this-uninit, public field setter) | 10 | 5 | actionable | Точечные semantic-фиксы super/class fields | S–M |
| Private getter/setter is-not-own-property (runtime) | 8 | 4 | actionable | Private accessor semantics (own property/get/set brand) | S–M |
| Private/super access early errors | 8 | 4 | actionable | Parser/compiler early errors `super.#private` / invalid private access | S |
| Static field propname constructor/prototype early errors | 8 | 4 | actionable | Parser early errors static field `constructor`/`prototype` | S |
| Class heritage arrow/array early error | 4 | 2 | actionable | Parser ранняя ошибка `class extends` с arrow/array-literal heritage | S |
| Private field в object destructuring pattern | 4 | 2 | actionable | Parser запрет private field в object destructuring binding | S |
| Private brand/evaluation order | 2 | 1 | actionable | Порядок проверки private brand/evaluation order | S–M |

#### Cross-feature runs, вынесенные из class — 52 runs / 26 файлов

| Целевой кластер | Runs | Файлов | Причина переноса |
|---|---:|---:|---|
| `derived-constructor (Iterator constructible)` | 38 | 19 | `class extends Iterator` default derived/super constructor (общий корень с iterator-helpers) |
| `String.replaceAll / Symbol.replace` | 4 | 2 | replaceAll replacer — regexp/String, не class |
| `explicit-resource-management / using name inference` | 4 | 2 | name inference class в using/await-using |
| `Object / Reflect.construct` | 2 | 1 | `Object/subclass-object-arg.js` |
| `destructuring / assignment-target early errors` | 2 | 1 | `staging/sm/expressions/destructuring-pattern-parenthesized.js` |
| `global-lexical-env (harness include const)` | 2 | 1 | `Function/prototype/toString/proxy-class.js` (`assertNativeFunction`) |

#### derived constructor — общий кластер

- **Iterator constructible**: **400 runs / 200 файлов** (все с `iterator-helpers` +
  `class`/Iterator; ранее учитывались как 38 runs/19 файлов в class и 400/200 в
  iterator-helpers — это пересечение по одним и тем же runs, не два разных
  бага). Корень: `FIteratorCtor`/`FAsyncIteratorCtor` в `jsstdlib.pas` создаются
  через `NewNativeFunction`, но не имеют `IsConstructor := True`; default
  derived constructor и `super()` для `class X extends Iterator` падают на
  проверке конструктора. Это **не** `TJSProxy.DefaultValue` из R-01 (другой
  корень). **Статус 2026-12-24: исправлено** (`IsConstructor := True` для обоих
  + абстрактная проверка NewTarget в конструкторах; регрессия
  `tests/cases/iterator_constructor.js`). Точечный прогон 400 runs:
  208 passed, 172 остались known-failure (другие семантики iterator helpers),
  20 timeout (10 файлов `get-next-method-only-once`/
  `exhaustion-does-not-call-return` — helper заново читает `next`/свежий
  генератор; отдельный баг). Минимальный репро до фикса:
  `class C extends Iterator {}; new C()` → `TypeError: invalid derived
  constructor`; с явным `constructor(){ super(); }` → `TypeError: invalid
  super constructor`.
- **Отдельный корень**: `test/staging/sm/class/superCallOrder.js` — **2 runs /
  1 файл**, `invalid super constructor` при динамическом prototype dispatch /
  порядке проверки конструктора super; same symptom, different root.

#### resizable-arraybuffer — 384 runs / 192 файла

| Подпричина | Runs | Файлов | Классификация | Что делать |
|---|---:|---:|---|---|
| `ctors`/`floatCtors` not defined (harness include const) | 374 | 187 | cross-cluster (global lexical env, исправлено) | Сохранение global lexical env между ExecuteFile; после фикса 358 pass, 16 вскрыли семантику |
| Atomics retrieve-length-before-index-coercion (non-shared/resize) | 8 | 4 | actionable (resizable ArrayBuffer) | Исправить порядок retrieve length / coercion для resizable/detached |
| `RangeError: typed array index out of bounds` (Atomics notify resize-to-zero) | 2 | 1 | actionable (resizable ArrayBuffer) | Исправить resize-to-zero semantics |
| immutable ArrayBuffer (out-of-scope) | 72 файла excluded | — | documented debt | Явно вне плана (`feature-not-implemented`: 67 чистых + 5 с `import-bytes`); в 384 known-failure не входит |

После global-lexical-env фикса (rep6) 374 ReferenceError-прогона дали 358 pass
и 16 новых actionable semantic failures: `Array.lastIndexOf` (4),
`Array.toLocaleString` shrink (2), `Object.freeze`/`seal`/`preventExtensions`
variable-length typed arrays (6), `TypedArray.prototype.set` (2),
`Reflect.preventExtensions` (2); итого остаточный resizable-arraybuffer
кластер ≈ 26 runs (16 новых + 10 прежних actionable).

### R-07 iterator-helpers: hang fix и остаток

- 20 timeout (10 файлов `get-next-method-only-once`/`exhaustion-does-not-call-return`)
  исправлены: `StepCachedIterator` + `SourceNext`/`InnerNext`, `next` читается
  один раз; `IteratorHelperMethod` не проверяет callable `next` до первого
  `next()`. Регрессия `tests/cases/iterator_helpers_cached_next.js`.
- Точечный 400-run derived subset: 208→248 passed, 172→152 known-failure,
  20→0 timeout.
- `--feature iterator-helpers` (571 файл / 1142 запуска): 884 passed,
  258 known-failure, 0 timeout, 0 crash (из них 152 в derived-подмножестве,
  106 прочих iterator-helper semantics); triage следующего шага — 258.
- Validation order + close on validation failure (56/28) исправлены, плюс
  object-literal `__proto__` (нужен для 10 файлов) → 940 passed / 202 known.
  Дополнительно закрыты Helper completed state + flatMap inner + helper
  `.return()`/IteratorClose + take exhaustion close + drop no-value-read →
  **1028 passed / 114 known-failure, 0 timeout, 0 crash**. Milestone
  iterator-helpers: 522 (полный прогон до фиксов) → 258 → **114** known.
- Iterator.from / %WrapForValidIterator% / GetIteratorFlattenable (34 runs)
  исправлены 2026-12-25: `GetIteratorFlattenable` с primitive String handling,
  fallback на iterator-объект, проверкой instance of Iterator и wrapper с
  сырым `next`/динамическим `return`; `Array.from` теперь видит `@@iterator`
  у примитивов; primitive String getter получает string receiver. Регрессия
  `tests/cases/iterator_from.js`.
- Остаток iterator-helpers закрыт 2026-12-25: `Error`/NativeError учитывают
  `newTarget.prototype` (`class X extends Error`), consumer-ы делают
  IfAbruptCloseIterator с сохранением исходной ошибки,
  `Iterator.prototype.constructor`/`@@toStringTag` — accessors через
  `SetterThatIgnoresPrototypeProperties`, `Object.prototype.toString`
  использует builtinTag по внутренним слотам (Math/JSON получили
  `@@toStringTag`), `ToPropertyDescriptor` читает поля в спековом порядке.
  Регрессии: `tests/cases/iterator_helpers_close.js`,
  `iterator_prototype_accessors.js`, `error_subclass.js`. Итог
  `--feature iterator-helpers`: 1028/114 → **1142 passed / 0 failed**,
  0 timeout, 0 crash (571 файл / 1142 запуска;
  `tmp/repro/iter_helpers_feature10.*`). Slice iterator-helpers зелёный;
  полный Test262 не запускался. Следующий кластер R-07 — dynamic-import.

### R-07 dynamic-import: triage (2026-12-25)

Свежий targeted-прогон `--feature dynamic-import` (FPC 3.2.2, Test262
`e4a5a93b463b02653ce963c58c9fabbfaec528d3`,
`tmp/repro/dynamic_import_feature.*`): 593 passed, 537 known-failure,
46 parse-error, 0 timeout, 0 crash; 381 excluded `feature-not-implemented`.
Сырой top: 202 `module not found: ./mo...`, 76 `./ev...`, 74 `./dy...`,
70 `Test262Error Expected...`, 40 `negative-wrong-type:SyntaxError`, далее
хвост по `./em`, `./2n`, `./ge` и одиночным сообщениям.

Partition 537 (279 файлов, строгая сумма):

| Подпричина | Runs | Файлов | Root cause (проверен) | Статус | Оценка |
|---|---:|---:|---|---|---:|
| Non-module `--test262-harness`: загрузка dynamic-import fixtures | 483 | 251 | `RunTest262File` (`JScript.lpr:137`) не ставит `OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta`; `run_full.py:298-326` копирует тест в `tests/.test262_tmp`, тогда как `./*_FIXTURE.js` лежат в каталоге Test262. Все flags `async`; fixtures существуют. Включает 409 module-not-found, 64 catch/eval-rqstd-abrupt, 4 for-await, 2 import-errored-module, 2 errored-cycle, 2 top-level-await waiting-module. | actionable (runner/CLI) | M |
| Parser: `new import(...).prop` принимается | 40 | 21 | `ParseNewExpression` (`jsparser.pas:3744-3754`) проверяет только `Callee.Kind = nkImportExpression`; member-chain скрывает ImportCall в `nkMemberExpression`. | actionable | S |
| Dynamic import options / import attributes | 14 | 7 | `RunDynamicImportJob` (`jsmodules.pas:2385-2410`) откладывает options в микрозадачу, считает null отсутствием, читает только `.with.type` через `Get` вместо синхронного EvaluateImportCall + EnumerableOwnPropertyNames, не проверяет все ключи/значения; `DynamicImport` (`jsmodules.pas:2512-2547`) не обрабатывает options синхронно. | actionable | M |

Вне 537: **46 parse-error / 24 файла** (44 trailing-comma-second / 23 файла —
парсер не принимает запятую после второго аргумента import; 2 `in` в
for-init / 1 файл — `FInAllowed=False` протекает в import arguments, хотя
грамматика требует `+In`). Статус triage: завершён; далее runner/parser fix.

### R-07 dynamic-import: runner fix + parser (2026-12-25)

- `JScript.lpr`: non-module `RunTest262File` теперь устанавливает
  `OnModuleResolve`/`OnModuleLoad`/`OnModuleImportMeta`, читает тест и вызывает
  `Evaluate` с referrer-ом исходного Test262-теста (optional 4-й CLI-аргумент
  referrer); `tests/test262/run_full.py` передаёт `str(test_path)` как referrer,
  сохраняя temp-копию для strict-префикса.
- `src/jscompiler.pas`: `ModuleSpecifier := FSourceName` выставляется и для
  script-кода, чтобы относительный dynamic import резолвился от каталога
  скрипта, а не cwd.
- `src/jsparser.pas`: `HasUnparenthesizedImportCall` запрещает
  `new import(...).member`; аргументы import получают `FInAllowed := True`
  (`AssignmentExpression[+In]`) и допускают `,` после второго аргумента.
- Регрессия: `tests/cases/dynamic_import_syntax.js`; минимальный репро
  `assignment-expression/additive-expr.js` до/после: 2/2 fail `module not
  found` → 2/2 pass.
- Проверки: module-goal **712/712** (`tmp/repro/module_runner_check.*`);
  `--feature dynamic-import`: 593 pass / 537 known / 46 parse-error → после
  runner 1070 / 60 / 46 → после parser **1156 pass / 20 known-failure /
  0 parse-error / 0 timeout / 0 crash** (630 файлов / 1176 запусков, 381
  excluded; `tmp/repro/dynamic_import_parser.*`).
- Остаток 20 / 10 файлов: 14 options/7 (import attributes — следующий шаг по
  плану), 2 `for-await-resolution-and-error-agen-yield` (значение
  `yield import(...)` в async generator не разворачивается до next), 2
  `import-fulfilled-member-of-errored-cycle` (ошибка cycle-root не
  пробрасывается при импорте C), 2 `usage-from-eval` (direct eval sourceName
  `<eval>` → dynamic import от cwd). `run_tests.sh` зелёный; ES5.1 8087/8087
  (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419). Полный
  Test262 не запускался.

### R-07 dynamic-import: closeout 0 known-failure (2026-12-25)

- Options/import attributes: синхронный `ParseDynamicImportOptions` в
  `jsmodules.pas` (`undefined` — нет options; `null`/primitive → TypeError;
  `with` object/undefined; EnumerableOwnPropertyNames по собственным
  enumerable string-ключам; все значения string; getter/ownKeys ошибки
  отклоняют Promise исходным значением; `TJSImportJob.ModuleType`).
  Регрессия `tests/cases/dynamic_import_options.js`.
- Eval referrer: `TJSCompiler` optional `AModuleReferrer`; direct eval
  сохраняет sourceName `<eval>`, но наследует `ModuleSpecifier` вызывающего
  скрипта/модуля.
- Async generator yield: `TJSAsyncGenerator.AwaitingYield` +
  `StartAsyncGeneratorYieldAwait`; значение yield await-ится, rejected yield
  возобновляет throw в точке yield.
- Cycle root: `StartEvaluation` для `jmsEvaluated`-члена errored-цикла
  переходит к `CycleRoot` и отклоняется его `EvalErrorValue`.
- Итог `--feature dynamic-import`: **1176/1176 pass** (630 файлов / 1176
  запусков, 0 known, 0 parse-error, 0 timeout, 0 crash; 381 excluded;
  `tmp/repro/dynamic_import_zero.*`); 7 option-файлов через `--only`:
  14/14 pass; module-goal 712/712; `run_tests.sh` зелёный; ES5.1 8087/8087
  (15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419). Milestone:
  iterator-helpers 0, module-goal 0, dynamic-import 0, regexp-modifiers
  460/460 runs. Полный Test262 не запускался.

### R-07 class: актуальный triage (2026-12-25)

Свежий `--feature class` (4842 файла / 9538 запусков): 8746 passed,
**614 known-failure / 307 файлов**, **178 parse-error / 89 файлов**,
0 timeout, 0 crash, 77 excluded (`tmp/repro/class_feature_current.*`).
Class-only partition совпадает с rep7: **602 runs / 301 файл**; cross-feature
остаток 12/6 (String.replaceAll 4/2, using name inference 4/2, Object
subclass 2/1, destructuring pattern 2/1). Derived-constructor 38/19 и
global-lexical proxy-class 2/1 ушли; `class extends Error` счётчик
class-feature не изменил. Parse-error 178/89 — отдельная категория
(R-05/R-06). Актуальные 20 подпричин class (602/301): ContainsArguments
120/60, Expected TypeError 112/56, дубликаты private names 56/28, прочие
syntax early errors 48/24, special/static method names 44/22, property
order/own keys 40/20, escaped keywords 32/16, Expected SyntaxError 24/12,
private token escapes 20/10, static private ctor 20/10, invalid ident escapes
16/8, Expected Test262Error 14/7, ASI fields 12/6, прочие assertion 10/5,
private getter/setter 8/4, private/super access 8/4, static field propname
8/4, heritage arrow/array 4/2, private field destructuring 4/2, private
brand/eval order 2/1. Следующий приоритет — ContainsArguments (120/60), затем
Expected TypeError (112/56); фиксы class не начинались.

### R-07 class: ContainsArguments закрыт (2026-12-25)

- `jsast.pas`: `JSHasArguments` (IdentifierReference `arguments`; function
  forms — граница, arrows/class keys/field initializers обходятся; binding
  имена не считаются).
- `jsparser.pas`: early error для field initializer (public/private/static) и
  static block; computed field key не проверяется (arguments в ключе
  допустим).
- `jsopcode.pas`/`jscompiler.pas`/`jsvm.pas`: `InClassFieldInitializer` на
  proto/compiler, наследуется только arrow; `DirectEval` передаёт контекст в
  `EvalInEnvEx`, direct eval в field/static initializer rejects SyntaxError
  при `JSHasArguments`.
- Регрессия: `tests/cases/class_field_arguments.js`.
- `--feature class`: 614/307 known → **470/235** (`class-only 458/229`,
  cross 12/6; исправлено 144 runs: 120 field syntax + 24 direct eval),
  parse-error 178/89, 0 timeout/crash; `tmp/repro/class_after_contains.*`.
- Parse-error overlap (178/89, пересечение файлов с known-failure = 0):
  escaped/ASI class fields/methods 84/42 → да (Escaped keywords/ASI class
  elements + ASI class fields); escaped reserved-word method names 32/16 →
  да; private names environment (direct eval/computed key) 32/16 → да
  (private names/early errors); new.target direct eval in initializer 24/12 →
  да (Additional Early Error Rules for Eval Inside Initializer, sibling
  ContainsArguments); delete super property 6/3 → да (super property/early
  errors).
- Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419). Следующий шаг — Expected TypeError
  (112/56), ещё не начат. Полный Test262 не запускался.

### R-07 class: Expected TypeError закрыт (2026-12-25)

- Закрыты все **112 runs / 56 файлов** Expected TypeError; `--feature class`:
  **470/235 → 340/170 known-failure** (исправлено 130/65: 112 Expected
  TypeError + 14 computed-name coercion + 2 private runtime + 2 assertion),
  parse-error **178/89 → 170/85** (4 файла private names в computed
  properties), 0 timeout/crash, 9028 passed
  (`tmp/repro/class_after_typeerror_final.*`).
- `src/jscompiler.pas`/`src/jsopcode.pas`: runtime-префикс private-имён на
  каждую оценку класса (`opNewPrivatePrefix`), скрытые lexical-переменные
  ключей/brand; вычисление computed property names после heritage в порядке
  объявления и однократный `ToPropertyKey`; раздельные операции
  `opPrivateFieldGet/Put`, `opPrivateMethodGet/Put`, `opPrivateAccessorGet/Put`,
  `opPrivateFieldAdd`, `opPrivateMethodDefine`/`GetterDefine`/`SetterDefine`;
  `PrivateKind` и `EmitPrivateGet/Put`.
- `src/jsvm.pas`: `ResolvePrivateKey`, `RequirePrivateObject`,
  `PrivateBrandCheck`, `PrivateFindMember`; проверка brand, отказ proxy,
  TypeError для отсутствующего getter/setter, записи в method и дубликатов;
  `opInitClass` проверяет `IsConstructor(superclass)` до prototype lookup;
  default derived constructor инициализирует поля на объекте из `super()`.
- `src/jscore.pas`: class constructor `prototype` non-writable.
- `src/jsstdlib.pas`: `TJSStdlib.MarkRoots` — GC-корни внутренних
  iterator-helper/wrapper/async-helper/disposable-прототипов (реальный
  root-дефект, проявившийся в `sab_w5_test`).
- Регрессия: `tests/cases/class_evaluation_errors.js` (+ `.expected`);
  `async_generator.expected` синхронизирован со spec/Node-порядком после
  await-yield фикса; `modules_test` ожидает script referrer = source name.
- Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`. Полный Test262 не
  запускался. Следующий шаг — parser early errors consolidated (~346).

### R-07 class: parser cluster 1a (escapes) закрыт (2026-12-25)

- Закрыты все 1a escapes-подгруппы: special/static method early errors,
  escaped reserved-word method names (parse), private token escapes,
  invalid identifier escapes/ZWJ/ZWNJ. `--feature class`: **340/170 →
  200/138** (known-failure исправлено 140/70, parse-error 32/16), 0
  timeout/crash, 9200 passed (`tmp/repro/class_parser1a_final.*`).
- `src/jslexer.pas`: `#` убран из IdentifierStart; literal `#` — начало
  PrivateName, escaped `\u0023` и ZWJ/ZWNJ в IdentifierStart отклоняются;
  escapes проверяются по jsunicode `ID_Start`/`ID_Continue` (ZWJ/ZWNJ только
  в part; unassigned в UCD 15.1 допускаются для Unicode 16/17).
- `src/jsparser.pas` / `src/jsast.pas`: `TJSFunctionNode.IsMethod` исключает
  property-name методов/аксессоров из strict-проверки имени; early errors:
  non-static constructor только обычный метод (не async/generator/get/set),
  static element не `prototype`, private name не `#constructor`, static
  field не `constructor`/`prototype`.
- Побочно закрыты private whitespace, escaped `#`, static private
  constructor и static field propname early errors.
- Регрессия: `tests/cases/class_parser_escapes.js` (+ `.expected`).
- Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`. Полный Test262
  не запускался. P1 аудит MarkRoots — `SESSION_STATE_R07.md` §17.

### R-07 MarkRoots P1 закрыт + parser cluster 1b (ASI/escaped fields) закрыт (2026-12-25)

- `TJSCollections.MarkRoots`, `TJSIntlSupport.MarkRoots`,
  `TJSTypedArrays.MarkRoots` + вызовы в `TJSEngine.MarkExtraRoots`: закрыты
  FMap/FSet/FWeakMap/FWeakSet prototypes, 4 Intl prototype-поля,
  FSharedArrayBufferPrototype и остальные TypedArrays prototypes/ctors.
  Регрессия `tests/gc_test.lpr` (drop globals + GC + Map.groupBy/Intl/SAB);
  `sab_w5_test` зелёный.
- Parser 1b: `--feature class` **200/138 → 124/62** (known 76/38, parse
  76/38; 152 runs / 76 файлов), 0 timeout/crash, 9352 passed
  (`tmp/repro/class_parser1b.*`). `jsparser.pas`: `static`/`get`/`set` с
  `HasEscape` — обычные имена; `get`/`set` аксессор только перед
  ClassElementName (включая ASI `get\n*a(){}`); class field требует `;`,
  `}` или newline-before.
- Регрессия: `tests/cases/class_parser_asi_fields.js` (+ `.expected`).
- Проверки: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269); curated
  ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`. Полный Test262
  не запускался. Остаток parser: 84 negative + 62 parse (duplicates 56,
  new.target 24, private direct-eval 24, private names/object early errors
  12, static field semantics 8, private/super 8, super property 6, heritage
  array 4, private field destructuring 4). Дальше — private names environment
  + new.target eval.

### R-07 class remainder closed + timeout classification (2026-12-25)

- `--feature class`: **124/62 → 0/0**, 4842/4842 файлов, 9538/9538 runs
  passed, 77 excluded (62 feature + 15 host) (`tmp/repro/class_closed.*`).
  Milestone: **class 0, iterator-helpers 0, module-goal 0, dynamic-import 0,
  regexp-modifiers 230/230**. Регрессия `tests/cases/class_remainder.js`.
- Timeout: rep4 artifact overwritten; fresh full artifact = 56 timeout
  (76 − 20 iterator-hang). 28 файлов / 56 runs проверены при 60s: 14 runs
  закрыты (concat, 3× CharacterClassEscapes, replace-math, sort_large,
  deep WeakMap), 22 runs pass/known (<60 slow/false), 20 runs остаются
  slow-heavy (3 property-escapes Unicode17: 2 known ~56s + Unified >60s;
  7 Date dst exhaustive >60s) — documented, not DoS-hang.
- P0 fixes: concat max-safe check; RegExp simple-atom fast path;
  ExpandReplacement 64 MiB RangeError guard; TypedArray mergesort; collection
  hash index. Полный Test262 не запускался. Следующий шаг — полный Test262
  (~20 мин) для triage хвоста и regexp-v-flag.

### R-07 closeout: полный Test262, GC async-from-sync, Symbol family S, spread M (2026-12-26)

- **Полный Test262** (`run_full.py --test262 /home/andrey/PROJECTS/Test262 --jobs 8 --timeout 40`, выполнен пользователем 26 дек):
  **79312 passed / 5282 failed** (93.76% на selected, 41300/44313 файлов),
  timeout **31** (56 → 31 после P0-фиксов), class 0.
- **`harness-limitation: 72 → 0`**: это был не регрессия раннера, а артефакт
  параллельной пересборки `JScript` в 18:55; урок: полный Test262 не
  запускать параллельно с `compile.sh`.
- **GC P1**: `TJSAsyncFromSyncState.TraceChildren` теперь трассирует
  `AwaitPromise` (`src/jsvm.pas`); аудит `TraceChildren` в `jsvm.pas`/
  `jspromise.pas`/`jsstdlib.pas` других пропущенных Promise-полей не выявил.
  Регрессия: `tests/gc_test.lpr` (async-from-sync `for await` + GC).
- **Symbol family S**: `GetMethodValue` для String `replace`/`match`/`search`/
  `split`/`replaceAll`/`matchAll`; `Date.prototype[@@toPrimitive]` и базовый
  ToPrimitive; identity/name встроенных iterator-функций
  (`Array.prototype[@@iterator] === Array.prototype.values`,
  `String.prototype[@@iterator]` name `[Symbol.iterator]`, RegExp @@ methods
  names `[Symbol.*]`, arguments @@iterator использует общий intrinsic).
  Регрессии: `tests/cases/symbol_getmethod.js`, `date_to_primitive.js`,
  `builtin_iterator_identity.js`. `Symbol.prototype[@@toPrimitive]` оставлен
  spec-correct: hint игнорируется и возвращается symbol (Test262
  `staging/sm/Symbol/toPrimitive.js`); предложенная в rep21 ветка
  `hint="string"` → SymbolDescriptiveString не применялась.
- **Spread M**: `opArraySpread`/`ExpandArgs` используют iterator protocol для
  всех значений, кроме настоящего Array с неизменённым встроенным
  `@@iterator` (новый `TJSHeap.ArrayIteratorFunction`); string spread идёт
  через String iterator (code points); array-like fallback удалён. Регрессия:
  `tests/cases/spread_iterator_protocol.js`; `spread.js` обновлён на iterable
  object.
- **Проверки**: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269);
  curated ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`
  (при `--timeout 40` — 7303/7306 из-за 3 известных медленных
  `TypedArray/copyWithin/*detached*`); `gc_test` и `sab_w5_test` зелёные.
  Точечные `--feature` по 15 Symbol*-фичам сохранены в
  `tmp/repro/symbol_features/*`; после Date constructor/toJSON
  `--feature Symbol.toPrimitive` — 412/434 passed (22 known-failure).
- **Карта следующих сессий** (rep21/rep22): RegExp @@ delegation L (~324 runs)
  — отдельной сессией после S/M; async/generators L-корни (Promise
  assimilation, async iterator record/cached next, IteratorClose в async,
  yield* throw) — после Symbol family. Полный Test262 в этой сессии не
  запускался.
- **`Symbol.prototype[@@toPrimitive]` — не дефект**: по спеке hint
  игнорируется и всегда возвращается symbol; Test262
  `staging/sm/Symbol/toPrimitive.js` это проверяет.
- **`--timeout 40` vs `--timeout 60`**: 3 timeout на
  `TypedArray/prototype/copyWithin/*detached*` при 40s — известные медленные
  тесты, не регрессия; curated ES2015–ES2026 прогонять с `--timeout 60`.

#### RegExp @@ delegation (Symbol family L, ~324 runs) — разбиение

Каждый метод: репро по спеке → реализация без delegation-хака → регрессия →
`run_tests.sh`, `run_es5.py`, `run_es2015.py --timeout 60`, точечный
`--feature Symbol.<method>`.

1. **[closed] `RegExp.prototype[@@match]` (S/M)** — 22.2.6.8: generic
   receiver, flags через Get, GetMethod(rx, "exec") с fallback на RegExpExec
   (встроенный `RegExpBuiltinExec`), SetLastIndex(0) и цикл с
   AdvanceStringIndex для global, один exec для non-global, TypeError на
   не-объектном результате. Прогон: 86/86 файлов, 172/172 runs.
2. **[closed] `RegExp.prototype[@@replace]` (M/L)** — 22.2.6.11: functional
   replacer, `$`-подстановки (`$&`, `` $` ``, `$'`, `$$`, `$n`/`$nn`,
   `$<name>`), named groups, lastIndex для global/sticky, AdvanceStringIndex,
   TypeError на не-объектном результате exec. Прогон: 95/95 файлов,
   188/188 runs.
3. **[closed] `RegExp.prototype[@@matchAll]` (M)** — 22.2.6.9:
   SpeciesConstructor, создание RegExp String Iterator с next/return,
   lastIndex, AdvanceStringIndex, generic exec. Прогон: 61/61 файлов,
   122/122 runs.
4. **[closed] `RegExp.prototype[@@split]` (M)** — 22.2.6.14:
   SpeciesConstructor, generic receiver, flags/split-компиляция (`y`/`u`),
   цикл exec с lastIndex и AdvanceStringIndex, корректные пустые совпадения.
   Прогон: 54/54 файлов, 108/108 runs.

Дополнительно закрыт `RegExp.prototype[@@search]` (35/35 файлов, 70/70 runs) и
delegation-хак `SymbolStringCallback` удалён. Зависимости: `RegExpExec`,
`GetSubstitution`, `SpeciesConstructor`, `RegExp String Iterator`;
String-методы `match/search/matchAll/replace/replaceAll/split` переведены на
Object-only dispatch до ToString(this), передачу исходного thisValue и
RegExpCreate+Invoke fallback. `RegExp` constructor использует `IsRegExp` и
internal source/flags; `RegExp.prototype.toString` читает source/flags через
Get (канонический порядок). Annex B `RegExp.prototype.compile` реализован
(23/23 файлов каталога compile), поскольку нужен annexB-тестам @@split.
Регрессии: `regexp_symbol_match/replace/matchall/split/search.js`,
`regexp_compile.js`.

**Проверки после закрытия**: `run_tests.sh` зелёный; ES5.1 8087/8087
(15269/15269); curated ES2015–ES2026 7306/7306 (14419/14419) при
`--timeout 60`. Полный Test262 в этой сессии не запускался — milestone после
Symbol family.

**Полный Test262 26 дек, 13:19→13:39 (ручной запуск)**: 79873 passed /
4721 failed (94.4% на selected, 41582/44313 файлов = 93.8%), с 08:45
+561 passed. Symbol family: `Symbol` 122→90, `species` 128→82, `iterator`
78→62; `replace`/`match`/`matchAll`/`split`/`toPrimitive` вне top-20 (были
98/92/68/56/60). RegExp @@ delegation закрыт.

### R-07 named/v S/M fixes (2026-12-26, rep25)

- **`v` syntax**: `ParseClassVSet` проверяет `ClassSetReservedDoublePunctuator`
  (ES2024, кроме операторов `&&`/`--`), raw `ClassSetSyntaxCharacter` и
  невалидные `\q`-символы; `ParseEscape` отвергает `\q` без `{` в `u/v`;
  `ParseQString`/`ReadClassChar` не пропускают raw `]`, `[`, `{`, `}`, `/`,
  `|`, `-`, `(`. `\q{...}` — обычный ClassSetOperand: set-операции над ним
  валидны; negated-класс с multi-char/пустой строкой из `\q` — early error
  (`MayContainStrings`), одиночный code point допустим. AGENTS.md приведён к
  точной формулировке (старая фраза «rejected» не соответствовала коду/спеке).
  Регрессии: `regexp_v_double_punctuators.js`, `regexp_q_without_brace.js`.
- **`v` folding length**: `MatchClass` выбирает самую длинную строку по
  числу code points (`StringCodePointCount`), не по UTF-16 units. Регрессия
  `regexp_v_q_length.js`.
- **Named groups**: `CollectNamedGroupNames` пропускает только валидные
  `RegExpIdentifierName`; Annex B `\k` fallback (`\k<a>` без named-групп —
  литерал) сохранён; invalid/unknown при наличии named-групп и в `u` —
  SyntaxError. Регрессия `regexp_named_group_edges.js`.
- **Replace substitution**: fallback `String.prototype.replace` без
  `@@replace` выполняет spec-строковый поиск (RegExp ToString), а не
  regex-fallback; `ExpandReplacement`/`MakeReplacement` заменены единым
  `GetSubstitutionValue` (+ functional replacer без `groups` для строки,
  Symbol-check результата, ToString(replaceValue) до поиска). Регрессия
  `regexp_replace_substitution.js`.
- **`\P`+`i`**: standalone `PropertyMatch` для `v` использует complement
  case-fold замыкания (согласовано с `[^\p]`/`\P` в v-классе); для `u`
  сохранён raw-complement/canonicalize. Регрессия
  `regexp_property_negated_fold.js`. `RegExp.prototype.unicodeSets` getter
  возвращает TypeError для объектов без `[[OriginalFlags]]`.
- **Проверки**: `run_tests.sh` зелёный; ES5.1 8087/8087 (15269/15269);
  curated ES2015–ES2026 7306/7306 (14419/14419) при `--timeout 60`.
  Точечный `--feature regexp-v-flag`: 190/380 runs passed; остаток —
  emoji string properties (accepted debt) и negative-parse regex-literal
  тесты (ранняя валидация v-паттернов в lexer/parser). Полный Test262
  после этих фиксов не запускался. rep25-карта:
  `tmp/repro/regexp_named_v_analysis.md`. Следующие отдельные сессии:
  v-lexer `InClass` proper model и async/generators (rep22).

**Осталось по Symbol family / следующая сессия**: async/generators L-корни из
rep22 (Promise thenable assimilation/microtasks, async iterator record/cached
next, async IteratorClose, `yield*` throw). До закрытия RegExp @@ они не
начинались; теперь следующий шаг — они. Полный Test262 не запускать до
milestone после Symbol family.

## 3. Порядок выполнения и зависимости

1. **Этап 0 (блокирующий инфраструктурный, R-04 первая часть).** Доработать `run_full.py`: инкрементальная запись артефактов + полная схема `report-full.json` + метаданные окружения. **Без этого запрещено запускать полный прогон** (иначе снова потеряем артефакты при прерывании).
2. **Этап 1 (R-01, R-02).** Полный прогон новым раннером → извлечь все `crash` и `Invalid date/timestamp` → минимальные репро → исправить движок → регрессии → повторный прогон краш-кластера. Это приоритет перед любыми семантическими исправлениями: краши маскируют остальные ошибки.
3. **Этап 2 (R-05, R-06, R-07).** По полному `failures-full.csv` разобрать `timeout`, `parse-error` и массовые `known-failure` кластеры Annex B; править движок кластерами, после каждого кластера — `./tests/run_tests.sh` и `python3 tests/test262/run_es5.py --jobs 8` (регрессия ES5.1).
4. **Этап 3 (R-03, R-08).** Исправить `regexp-modifiers` (17 уникальных падений smoke) и module-goal harness (32 падения smoke); проверить выборочными `--feature`/`--flag` прогонами, затем полным прогоном. **Отклонение порядка (2026-12-24):** `R-03` и `R-08` выполнены до полного прогона этапов 1–2; `R-01`/`R-02` закрыты по уже имеющимся `failures-full.csv` и точечному перегону 51 файла (`run_full.py --only`), финальный полный прогон остаётся этапом 5.
5. **Этап 4 (R-09).** Привести категории/reason-имена к единому словарю, устранить расхождения 274 vs 275 и 11 vs 12 по полному `excluded-full.csv`.
6. **Этап 5 (финальный полный прогон).** Запустить `python3 tests/test262/run_full.py --test262 /home/andrey/PROJECTS/Test262 --jobs 8 --timeout 10` без `--only`/`--limit`/`--feature`, получить полный комплект артефактов, сверить арифметику и категории.
7. **Этап 6 (R-10, R-11, R-12).** Только послеFactов финального прогона синхронизировать `README.md`/`README.ru.md`, `docs/ARCHITECTURE.md`/`.en.md`, `AGENTS.md`/чек-листы; развести authoritative и partial артефакты; записать итоговый статус в §24.10.7.

**Зависимости:** R-01/R-02/R-05/R-06/R-07/R-09/R-10 зависят от R-04 (полные артефакты); R-10/R-11/R-12 зависят от финального прогона; R-03 и R-08 независимы друг от друга и могут выполняться параллельно после Этапа 1.

## 4. Что НЕ входит в план

Следующее явно вынесено за рамки и остаётся `feature-not-implemented` / `host-required` / out-of-scope по `README.md:121-125`, `docs/ARCHITECTURE.md:71-73,4981,5424,5426`:

- **Temporal** (4639 в feature-бакетах + 2137 под `path:intl402`, всего 6776 файлов) и `Intl.Era-monthcode` — Stage D, вне плана (`F-11`).
- **decorators** (31 файл) — Stage 3 proposal (`F-10`).
- **source-phase-imports / source-phase-imports-module-source** (253 / 109 файлов) и `$262.AbstractModuleSource` (host-required) — Stage D (`F-05`).
- **immutable ArrayBuffer** (72 файла) — явно исключено (`F-13`).
- **Полный CLDR/Intl** (`path:intl402`: 3421 файл) — решение 2026-12-22: достаточно встроенных локалей + программных параметров/JSON (`AGENTS.md`).
- **Host-примитивы Test262** `$262.agent` (112) и `$262.AbstractModuleSource`
  — не заглушаются, остаются `host-required`; `$262.IsHTMLDDA` реализован
  в rep50/rep51 (42 файла / 84 runs); `$262.createRealm`/`cross-realm` (446
  runs / 284 файла) — `manual_review`, запланирован отдельной multi-realm
  сессией (фейковый realm запрещён) (`F-14`, `F-15`, `F-16`, `F-17`).
- **Доработка `DAP`/браузерного `Worker` global/`importScripts`** — отдельные внешне заблокированные треки (`AGENTS.md`, `ARCHITECTURE.md`).
- **Правки файлов `/home/andrey/PROJECTS/Test262`** и ослабление `$262`-harness — запрещены без исключений.

## 5. Критерии приёмки (исторический чек-лист; фактические итоги — banner и `bugs/rep51.txt`)

- [x] Полный комплект артефактов одного воспроизводимого запуска: rep51 —
  `tmp/repro/full_after_scope.{json,jsonl,excluded.csv,failures.csv,log}`
  (START/END, commit Test262 `e4a5a93b…`, FPC 3.2.2, ОС, полная команда,
  jobs, timeout, SUMMARY; ключи отчёта из R-04 присутствуют).
- [x] Арифметика отчёта сходится: `total_files`, `fixtures`, `expected runs`,
  `selected_files`, `excluded_files`, `runs`, `passed_runs`, `failed_runs`,
  `exclusion_categories`, `failure_buckets`, `known_failure_by_feature`
  (`AGENTS.md:242-246,270-271`); rep51: 86 165 + 17 587 = 103 752, 294 fixture.
- [x] `crash` = 0 (82 прогона R-01 триажированы до репро и исправлены; точечный перегон 44 crash-файлов через `run_full.py --only` — 0 `crash`), `Invalid date/timestamp` = 0 (R-02; 7/7 файлов, 14/14 запусков прошли) (`F-26`, `F-29`). Финальный полный прогон rep51: 0 `crash`, 0 `timeout`, 0 `Invalid date/timestamp`.
- [x] `feature:regexp-modifiers` (230 файлов) не исключается как `feature-not-implemented`, 34 smoke-падения устранены (`F-01`): 2026-12-24, `--feature regexp-modifiers` → 230/230 файлов, 460/460 запусков, 0 падений, 0 исключений; `run_tests.sh` и ES5.1 8087/8087 зелёные.
- [x] Реализованные module-фичи (`flag:module`, `dynamic-import`, `import-attributes`, `json-modules`, `import.meta`, `top-level-await`, `arbitrary-module-namespace-names`, `export-star-as-namespace-from-module`) не имеют `harness-limitation` по runner-причине; 32 smoke-падения разобраны (`F-02`, `F-03`, `F-06`…`F-08`). 2026-12-24: `--flag module --limit 100` → 79/79 runs passed, 0 failed (21 excluded: 8 `host-required`, 13 `feature-not-implemented`); `--flag module` (843 matched) → 712/712 runs passed, 0 failed, 131 excluded (11 `host-required`, 120 `feature-not-implemented`: `import-defer`, `import-text`/`import-bytes`, `ShadowRealm`, `source-phase-imports`, `nonextensible-applies-to-private`).
- [ ] `timeout` (118), `parse-error` (402) и Annex B `known-failure` кластеры из `Errors2.md` разобраны пофайлово, причины устранены или явно задокументированы как внешне заблокированные (`F-27`, `F-28`).
- [ ] Категории `host-required` / `harness-limitation` / `feature-not-implemented` / `known-failure` / `overclaim` не смешаны; reason-имена `harness:$262.*` заменены на `host-required`; расхождения 274 vs 275 и 11 vs 12 объяснены (`F-17`, `F-32`).
- [ ] Каждая из фич R-10 (`ShadowRealm`, `import-text`, `import-defer`, `arbitrary-module-namespace-names`, `export-star-as-namespace-from-module`, 14 proposal-фич из `FINDINGS.md:283`) явно зафиксирована в `README`/`ARCHITECTURE` как out-of-scope/accepted debt (`F-04`, `F-05`, `F-09`…`F-13`, `F-18`…`F-20`).
- [x] README/Verification и ARCHITECTURE §24.10.7 описывают `run_full.py`, артефакты и ограничения без заявления «полный Test262 пройден» (`F-30`, `F-31`, `FINDINGS.md:250-267`); актуализировано документационным аудитом 2026-12-28.
- [x] Частичные `tmp/*` и `smoke-*` помечены как исторические/неавторитетные; правки Фазы 2 зафиксированы в документации (`F-35`, `F-36`); актуальный полный baseline — `tmp/repro/full_after_scope.*`.
- [x] `./compile.sh`, `./tests/run_tests.sh`, `python3 tests/test262/run_es5.py --jobs 8`, `python3 tests/test262/run_es2015.py --jobs 8` зелёные (по отчётам rep50/rep51); полный отчёт rep51 сопровождается ссылками на артефакты, commit Test262, версию FPC, ОС и команду воспроизведения.
