#!/bin/sh
set -e

FPC=/home/andrey/fpcupdeluxe/fpc/bin/x86_64-linux/fpc.sh
if [ ! -x "$FPC" ]; then
  FPC=fpc
fi

mkdir -p lib/x86_64-win64
exec "$FPC" JScript.lpr \
  -MObjFPC -Scghi -Cg -O1 -gw3 -gl -l -vewnhibq \
  -Twin64 -Px86_64 \
  -Fi./src -Fu./src \
  -FU./lib/x86_64-win64 -FE. -o./JScript_win64.exe
