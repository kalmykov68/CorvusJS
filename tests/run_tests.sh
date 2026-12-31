#!/bin/sh
set -e
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
"$ROOT/compile.sh" >/dev/null
FAILED=0
OUT="$ROOT/tests/.actual.out"
mkdir -p "$ROOT/tests/lib"
for JS in "$ROOT"/tests/cases/*.js; do
  EXP="${JS%.js}.expected"
  [ -f "$EXP" ] || continue
  "$ROOT/JScript" "$JS" >"$OUT" 2>&1 || true
  if ! diff -u "$EXP" "$OUT" >/dev/null; then
    echo "FAIL: $(basename "$JS")"
    diff -u "$EXP" "$OUT" || true
    FAILED=1
  else
    echo "ok: $(basename "$JS")"
  fi
done
"$ROOT/JScript" <"$ROOT/tests/repl_input.txt" >"$OUT" 2>&1 || true
if ! diff -u "$ROOT/tests/repl.expected" "$OUT" >/dev/null; then
  echo "FAIL: repl"
  diff -u "$ROOT/tests/repl.expected" "$OUT" || true
  FAILED=1
else
  echo "ok: repl"
fi
( cd "$ROOT" && ./JScript --debug tests/debug_cli.js \
    <tests/debug_cli_input.txt ) >"$OUT" 2>&1 || true
if ! diff -u "$ROOT/tests/debug_cli.expected" "$OUT" >/dev/null; then
  echo "FAIL: debug_cli"
  diff -u "$ROOT/tests/debug_cli.expected" "$OUT" || true
  FAILED=1
else
  echo "ok: debug_cli"
fi
if ! "$ROOT/tests/module_cli_test.sh"; then
  FAILED=1
else
  echo "ok: module_cli"
fi
if ! "$ROOT/exttest/run_exttests.sh"; then
  FAILED=1
else
  echo "ok: exttest"
fi
rm -f "$OUT"
if command -v python3 >/dev/null 2>&1; then
  if command -v node >/dev/null 2>&1; then
    if ! python3 "$ROOT/scripts/fuzz_compare.py" --cases 40 \
        --seed 20261222; then
      FAILED=1
    fi
  else
    echo "skip: fuzz_compare (node not found)"
  fi
fi
if command -v fpc >/dev/null 2>&1; then
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/thread_test" "$ROOT/tests/thread_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/thread_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: thread_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/gc_test" "$ROOT/tests/gc_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/gc_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: gc_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/workers_test" "$ROOT/tests/workers_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/workers_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: workers_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/sab_w5_test" "$ROOT/tests/sab_w5_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/sab_w5_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: sab_w5_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/host_test" "$ROOT/tests/host_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/host_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: host_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/lazy_identifier_test" "$ROOT/tests/lazy_identifier_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/lazy_identifier_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: lazy_identifier_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/lazy_property_test" "$ROOT/tests/lazy_property_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/lazy_property_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: lazy_property_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/indexed_property_test" "$ROOT/tests/indexed_property_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/indexed_property_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: indexed_property_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/modules_test" "$ROOT/tests/modules_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/modules_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: modules_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/global_lexical_env_test" "$ROOT/tests/global_lexical_env_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/global_lexical_env_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: global_lexical_env_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/unhandled_test" "$ROOT/tests/unhandled_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/unhandled_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: unhandled_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/deferred_test" "$ROOT/tests/deferred_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/deferred_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: deferred_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/debug_test" "$ROOT/tests/debug_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/debug_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: debug_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/threaded_runner_test" "$ROOT/tests/threaded_runner_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/threaded_runner_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: threaded_runner_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/budget_test" "$ROOT/tests/budget_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/budget_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: budget_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/events_test" "$ROOT/tests/events_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/events_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: events_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/protect_test" "$ROOT/tests/protect_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/protect_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: protect_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/fs_test" "$ROOT/tests/fs_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/fs_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: fs_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/intl_file_test" "$ROOT/tests/intl_file_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/intl_file_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: intl_file_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/intl_programmatic_test" "$ROOT/tests/intl_programmatic_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/intl_programmatic_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: intl_programmatic_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/intl_w6_test" "$ROOT/tests/intl_w6_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/intl_w6_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: intl_w6_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/tooling_w6_test" "$ROOT/tests/tooling_w6_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/tooling_w6_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: tooling_w6_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/profiler_test" "$ROOT/tests/profiler_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/profiler_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: profiler_test build"
    FAILED=1
  fi
  if fpc -MObjFPC -Fu"$ROOT/src" -FU"$ROOT/tests/lib" -FE"$ROOT/tests" \
      -o"$ROOT/tests/memory_test" "$ROOT/tests/memory_test.lpr" >/dev/null 2>&1; then
    if ! "$ROOT/tests/memory_test"; then
      FAILED=1
    fi
  else
    echo "FAIL: memory_test build"
    FAILED=1
  fi
fi
exit $FAILED
