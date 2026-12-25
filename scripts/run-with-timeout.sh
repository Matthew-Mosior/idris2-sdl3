#!/usr/bin/env bash
# GNU timeout supervises the complete child process group, including Pack's
# descendants. Its kill-after deadline also bounds jobs ignoring SIGTERM.
set -euo pipefail
(( $# >= 2 )) || { echo "Usage: $0 SECONDS [--] COMMAND [ARG ...]" >&2; exit 2; }
seconds=$1
shift
[[ $seconds =~ ^[1-9][0-9]*$ ]] || { echo "Positive integer timeout required" >&2; exit 2; }
if [[ $1 == -- ]]; then shift; fi
(( $# > 0 )) || { echo "Command required" >&2; exit 2; }
if command -v gtimeout >/dev/null 2>&1; then
    timeout_command=gtimeout
elif command -v timeout >/dev/null 2>&1; then
    timeout_command=timeout
else
    echo "GNU timeout required (on macOS: brew install coreutils)" >&2
    exit 127
fi
# Exit 124 on an ordinary timeout, 137 if the kill-after signal is needed.
# Otherwise propagate the child command's exit status without translation.
exec "$timeout_command" --verbose --kill-after=2s "${seconds}s" "$@"
