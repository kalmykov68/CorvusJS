#!/bin/sh
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
VERSION=${VERSION:-$(date -u +%Y.%m.%d)}
OS=$(uname -s | tr '[:upper:]' '[:lower:]')
ARCH=$(uname -m)
NAME="jscript-${VERSION}-${OS}-${ARCH}"
STAGE="$ROOT/tmp/release/$NAME"
DIST="$ROOT/dist"

if [ "${SKIP_TESTS:-0}" != "1" ]; then
  "$ROOT/tests/run_tests.sh"
else
  "$ROOT/compile.sh"
fi

rm -rf "$STAGE"
mkdir -p "$STAGE" "$DIST"

cp "$ROOT/JScript" "$STAGE/"
cp "$ROOT/README.md" "$ROOT/README.ru.md" "$ROOT/LICENSE" "$ROOT/compile.sh" \
  "$ROOT/JScript.lpr" "$ROOT/JScript.lpi" "$STAGE/"
cp -R "$ROOT/src" "$ROOT/docs" "$ROOT/bench" "$ROOT/tests" \
  "$ROOT/scripts" "$STAGE/"

# В архив не попадают сборочные артефакты тестов и внешние Test262-данные.
rm -rf "$STAGE/tests/lib" "$STAGE/tests/.test262_tmp"
rm -rf "$STAGE/bench/__pycache__" "$STAGE/tests/test262/__pycache__"
rm -f "$STAGE/tests/.actual.out" "$STAGE/tests/thread_test" \
  "$STAGE/tests/gc_test" "$STAGE/tests/workers_test" "$STAGE/tests/host_test" \
  "$STAGE/tests/deferred_test" "$STAGE/tests/debug_test" \
  "$STAGE/tests/budget_test" "$STAGE/tests/events_test" \
  "$STAGE/tests/protect_test" "$STAGE/tests/fs_test" \
  "$STAGE/tests/compile_test" "$STAGE/tests/parser_test" \
  "$STAGE/tests/lexer_dump"

ARCHIVE="$DIST/$NAME.tar.gz"
tar -C "$ROOT/tmp/release" -czf "$ARCHIVE" "$NAME"

if command -v sha256sum >/dev/null 2>&1; then
  ( cd "$DIST" && sha256sum "$NAME.tar.gz" > "$NAME.tar.gz.sha256" )
else
  ( cd "$DIST" && shasum -a 256 "$NAME.tar.gz" > "$NAME.tar.gz.sha256" )
fi

printf 'release: %s\n' "$ARCHIVE"
printf 'sha256:  %s\n' "$ARCHIVE.sha256"
