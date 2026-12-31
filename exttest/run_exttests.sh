#!/bin/sh
set -e
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
OUT="$ROOT/exttest/build/.actual.out"
BUILD="$ROOT/exttest/build"
FAILED=0
mkdir -p "$BUILD"
cleanup() { rm -f "$OUT" "$BUILD/.mem.out" "$BUILD/.emem.out" "$BUILD/.rmem.out"; }
trap cleanup EXIT

for JS in "$ROOT"/exttest/cases/*.js; do
  EXP="${JS%.js}.expected"
  [ -f "$EXP" ] || continue
  if ! "$ROOT/JScript" "$JS" >"$OUT" 2>&1; then
    echo "FAIL: $(basename "$JS") exited nonzero"
    cat "$OUT"
    FAILED=1
    continue
  fi
  if ! diff -u "$EXP" "$OUT" >/dev/null; then
    echo "FAIL: $(basename "$JS")"
    diff -u "$EXP" "$OUT" || true
    FAILED=1
  else
    echo "ok: $(basename "$JS")"
  fi
done

for M in "$ROOT"/exttest/modules/*.mjs; do
  EXP="${M%.mjs}.expected"
  [ -f "$EXP" ] || continue
  WANT=1
  case "$(head -n 1 "$EXP")" in
    ok*) WANT=0 ;;
  esac
  set +e
  "$ROOT/JScript" --module "$M" >"$OUT" 2>&1
  RC=$?
  set -e
  if [ "$RC" != "$WANT" ]; then
    echo "FAIL: $(basename "$M") status $RC (want $WANT)"
    cat "$OUT"
    FAILED=1
    continue
  fi
  if ! diff -u "$EXP" "$OUT" >/dev/null; then
    echo "FAIL: $(basename "$M")"
    diff -u "$EXP" "$OUT" || true
    FAILED=1
  else
    echo "ok: $(basename "$M")"
  fi
done

build_test() {
  name=$1
  shift
  mkdir -p "$BUILD/units/$name"
  if ! fpc -MObjFPC "$@" -Fu"$ROOT/src" -FU"$BUILD/units/$name" -FE"$BUILD" \
      -o"$BUILD/$name" "$ROOT/exttest/$name.lpr" >/dev/null 2>&1; then
    echo "FAIL: $name build"
    FAILED=1
    return 1
  fi
  return 0
}

if build_test parser_ext_test; then
  if "$BUILD/parser_ext_test" >"$OUT" 2>&1; then
    if grep -q '^parser_ext_ok$' "$OUT"; then
      echo "ok: parser_ext_test"
    else
      echo "FAIL: parser_ext_test output"
      cat "$OUT"
      FAILED=1
    fi
  else
    echo "FAIL: parser_ext_test"
    cat "$OUT"
    FAILED=1
  fi
fi

if build_test parser_mem_test -gh; then
  if "$BUILD/parser_mem_test" >"$BUILD/.mem.out" 2>&1; then
    if grep -q '^parser_mem_ok$' "$BUILD/.mem.out" && \
       grep -q '0 unfreed memory blocks : 0' "$BUILD/.mem.out"; then
      echo "ok: parser_mem_test"
    else
      echo "FAIL: parser_mem_test leaks"
      grep -E 'parser_mem_ok|unfreed memory blocks' "$BUILD/.mem.out" || true
      FAILED=1
    fi
  else
    echo "FAIL: parser_mem_test"
    head -20 "$BUILD/.mem.out" || true
    FAILED=1
  fi
fi

if build_test realm_ext_test; then
  if "$BUILD/realm_ext_test" >"$OUT" 2>&1; then
    if grep -q '^realm_ext_ok$' "$OUT"; then
      echo "ok: realm_ext_test"
    else
      echo "FAIL: realm_ext_test output"
      cat "$OUT"
      FAILED=1
    fi
  else
    echo "FAIL: realm_ext_test"
    cat "$OUT"
    FAILED=1
  fi
fi

if build_test realm_mem_test -gh; then
  if "$BUILD/realm_mem_test" >"$BUILD/.rmem.out" 2>&1; then
    if grep -q '^realm_mem_ok$' "$BUILD/.rmem.out" && \
       grep -q '0 unfreed memory blocks : 0' "$BUILD/.rmem.out"; then
      echo "ok: realm_mem_test"
    else
      echo "FAIL: realm_mem_test leaks"
      grep -E 'realm_mem_ok|unfreed memory blocks' "$BUILD/.rmem.out" || true
      FAILED=1
    fi
  else
    echo "FAIL: realm_mem_test"
    head -20 "$BUILD/.rmem.out" || true
    FAILED=1
  fi
fi

if build_test engine_mem_test -gh; then
  if "$BUILD/engine_mem_test" >"$BUILD/.emem.out" 2>&1; then
    if grep -q '^engine_mem_ok$' "$BUILD/.emem.out" && \
       grep -q '0 unfreed memory blocks : 0' "$BUILD/.emem.out"; then
      echo "ok: engine_mem_test"
    else
      echo "FAIL: engine_mem_test leaks"
      grep -E 'engine_mem_ok|unfreed memory blocks' "$BUILD/.emem.out" || true
      FAILED=1
    fi
  else
    echo "FAIL: engine_mem_test"
    head -20 "$BUILD/.emem.out" || true
    FAILED=1
  fi
fi

exit $FAILED
