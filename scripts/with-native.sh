#!/bin/sh
set -eu
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
export IDRIS2_LIBS="$root/support${IDRIS2_LIBS:+:$IDRIS2_LIBS}"
export LD_LIBRARY_PATH="$root/support${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
export DYLD_LIBRARY_PATH="$root/support${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
exec "$@"
