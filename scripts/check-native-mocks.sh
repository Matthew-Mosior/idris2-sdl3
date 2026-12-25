#!/usr/bin/env bash
# Compile and exercise all standalone native bridge fixtures, without SDL.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

flags=(-std=c11 -Wall -Wextra -Wpedantic -Werror -pthread)
case $# in
    0) ;;
    1)
        [[ $1 == --sanitize ]] || fail "Usage: $0 [--sanitize]"
        flags+=(-g -fsanitize=address,undefined -fno-omit-frame-pointer)
        export UBSAN_OPTIONS=halt_on_error=1
        export ASAN_OPTIONS=detect_leaks=0:halt_on_error=1
        ;;
    *) fail "Usage: $0 [--sanitize]" ;;
esac

command_words "${CC:-cc}"
compiler=("${command_parts[@]}")
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sdl3-mocks.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
for kind in callback thread async platform remaining; do
    echo "Checking $kind bridge"
    "$root/scripts/run-with-timeout.sh" 120 "${compiler[@]}" "${flags[@]}" \
        "$root/support/test-$kind-bridge.c" -o "$tmp/$kind"
    "$root/scripts/run-with-timeout.sh" 60 "$tmp/$kind"
done
