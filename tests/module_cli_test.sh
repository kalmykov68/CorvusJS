#!/bin/sh
set -e
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
OUT="$ROOT/tests/.module_cli.out"
GEN="$ROOT/tests/modules_cli/.gen_file_url.mjs"
cleanup() { rm -f "$OUT" "$GEN"; }
trap cleanup EXIT

run_check() {
  label=$1
  expected=$2
  shift 2
  if ! "$@" >"$OUT" 2>&1; then
    echo "FAIL: module_cli $label exited nonzero (got: $(cat "$OUT"))"
    exit 1
  fi
  if [ "$(cat "$OUT")" != "$expected" ]; then
    echo "FAIL: module_cli $label (got: $(cat "$OUT"))"
    exit 1
  fi
}

run_check mjs 'sum 42 dep 42 true' \
  "$ROOT/JScript" "$ROOT/tests/modules_cli/main.mjs"
run_check --module 'value 40' \
  "$ROOT/JScript" --module "$ROOT/tests/modules_cli/main_plain.js"
run_check dynamic 'dyn 40' \
  "$ROOT/JScript" "$ROOT/tests/modules_cli/dynamic.mjs"
run_check packages \
  'pkg main-entry module-entry index-entry scoped-main scoped-sub sub-entry dir-entry' \
  "$ROOT/JScript" "$ROOT/tests/modules_cli/packages.mjs"
run_check nested 'nested main-entry' \
  "$ROOT/JScript" "$ROOT/tests/modules_cli/nested/deep/deep.mjs"
run_check fileurl 'fileurl 40 true' \
  "$ROOT/JScript" "$ROOT/tests/modules_cli/file_url.mjs"
run_check spaceurl 'spaceurl true' \
  "$ROOT/JScript" "$ROOT/tests/modules_cli/space name.mjs"
run_check root-fileurl 'value 40' \
  "$ROOT/JScript" --module "file://$ROOT/tests/modules_cli/main_plain.js"

cat >"$GEN" <<EOF
import spaced from 'file://$ROOT/tests/modules_cli/space%20name.js';
print('staticfile', spaced);
EOF
run_check static-fileurl 'staticfile spaced' \
  "$ROOT/JScript" "$GEN"

if "$ROOT/JScript" "$ROOT/tests/modules_cli/bad.mjs" >"$OUT" 2>&1; then
  echo "FAIL: module_cli rejected module exited 0"
  exit 1
fi
if ! grep -q "Uncaught:.*module boom" "$OUT"; then
  echo "FAIL: module_cli rejection message (got: $(cat "$OUT"))"
  exit 1
fi
echo "module_cli ok"
