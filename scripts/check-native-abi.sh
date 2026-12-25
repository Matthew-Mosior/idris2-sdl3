#!/usr/bin/env bash
# Compare native exports, the loaded fingerprint and the SDL versions.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
[[ $# == 1 && -f $1 ]] || fail "Usage: $0 LIBRARY"
path="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
read_release
header="$root/support/sdl3-idris.h"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sdl3-abi.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

case $(uname -s) in
    Darwin) nm_flags=(-gU); dl_flags=() ;;
    Linux) nm_flags=(-D --defined-only); dl_flags=(-ldl) ;;
    *) fail "Unsupported native ABI checker platform" ;;
esac
sed -n 's/^.* \(idris_sdl3_[A-Za-z0-9_]*\)(.*);$/\1/p' "$header" | sort -u > "$tmp/expected"
"$root/scripts/run-with-timeout.sh" 60 nm "${nm_flags[@]}" "$path" > "$tmp/nm"
awk '$NF ~ /^_?idris_sdl3_[A-Za-z0-9_]+$/ { n=$NF; sub(/^_/,"",n); print n }' "$tmp/nm" |
    sort -u > "$tmp/actual"
[[ -s "$tmp/expected" ]] || fail "Empty native export inventory"
diff -u "$tmp/expected" "$tmp/actual" || fail "Native export mismatch"
hex=$(sed -n 's/^#define IDRIS_SDL3_ABI_FINGERPRINT UINT64_C(\(0x[0-9a-f]*\))$/\1/p' "$header")
[[ $hex =~ ^0x[0-9a-f]{16}$ ]] || fail "Missing native fingerprint in header"

command_words "${CC:-cc}"
compiler=("${command_parts[@]}")
"$root/scripts/run-with-timeout.sh" 120 "${compiler[@]}" -std=c11 -Wall -Wextra -Wpedantic -Werror \
    "$root/support/check-native-abi.c" -o "$tmp/probe" ${dl_flags[@]+"${dl_flags[@]}"}
"$root/scripts/run-with-timeout.sh" 60 "$tmp/probe" "$path" "$hex" "$minimum_sdl_code" "$maximum_sdl_code_exclusive"
printf 'Verified %d native exports, shim identity and SDL versions\n' "$(wc -l < "$tmp/expected")"
