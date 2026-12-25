#!/usr/bin/env bash
# Typecheck every registered local example and the profiling package.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
[[ $# == 0 ]] || fail "Usage: $0"
command_words "${PACK:-pack}"
pack=("${command_parts[@]}")
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sdl3-examples.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
local_packages > "$tmp/packages"
while IFS=$'\t' read -r name path ipkg; do
    case $name in
        *-example|sdl3-profile)
            echo "Checking $name"
            (cd "$root/$path" && "$root/scripts/run-with-timeout.sh" 300 "${pack[@]}" typecheck "$ipkg")
            ;;
    esac
done < "$tmp/packages"
