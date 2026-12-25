#!/bin/sh
# Copy the shim into an existing Chez application bundle directory.
set -eu
[ "$#" -eq 1 ] && [ -d "$1" ] || { echo "usage: $0 EXISTING_APP_DIRECTORY" >&2; exit 1; }
root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
case "$(uname -s)" in
    Darwin) ext=dylib ;;
    *) ext=so ;;
esac
install -m 755 "$root/support/libsdl3-idris.$ext" "$1/"
