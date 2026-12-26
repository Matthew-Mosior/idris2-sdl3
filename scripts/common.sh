#!/usr/bin/env bash
# Shared helpers for the development tools. Compatible with Bash 3.2.
set -euo pipefail
export LC_ALL=C

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

# Compatibility policy shared by generation and the native ABI checks.
# Encoded SDL versions use major * 1000000 + minor * 1000 + patch.
minimum_sdl_code=3004000
maximum_sdl_code_exclusive=4000000

# Read package metadata without evaluating the ipkg as shell code.
ipkg_field() {
    awk -v key="$2" '
        $0 ~ "^" key "[[:space:]]*=" {
            sub(/^[^=]*=[[:space:]]*/,""); sub(/[[:space:]]*$/,"")
            sub(/^"/,""); sub(/"$/,""); print
            if (++n > 1) exit 1
        }
    ' "$1"
}

read_binding_metadata() {
    package_version=$(ipkg_field "$root/sdl3.ipkg" version) ||
        fail "Unable to read a unique version from sdl3.ipkg"
    [[ $package_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
        fail "Invalid or missing numeric package version in sdl3.ipkg"

    # The historical candidate has a distinct human-readable release label.
    # Other package versions use the numeric version directly.
    release=$package_version
    release_status=release
    if [[ $package_version == 0.99.0 ]]; then
        release=1.0.0-rc.1
        release_status=release-candidate
    fi
}

# Preserve the canonical byte encoding used by the original fingerprint.
# This is serialized directly into the hash input, not read from a file.
canonical_release() {
    printf '{"maximum_sdl_code_exclusive": %s, "minimum_sdl_code": %s, "package_version": "%s", "release": "%s", "status": "%s"}' \
        "$maximum_sdl_code_exclusive" "$minimum_sdl_code" "$package_version" "$release" "$release_status"
}

sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum
    elif command -v gsha256sum >/dev/null 2>&1; then
        gsha256sum
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256
    else
        fail "A SHA-256 utility (sha256sum or shasum) is required"
    fi
}

# Read the local Pack manifest's documented subset; do not evaluate TOML
# as shell code. Both verification and example checks consume this list.
local_packages() {
    awk '
    function bad(msg) { print "FAIL: pack.toml: " msg > "/dev/stderr"; failed=1; exit 1 }
    function emit() {
        if (name == "") return
        if (type != "local" || path == "" || ipkg == "") bad("incomplete local package " name)
        if (seen[name]++) bad("duplicate package " name)
        printf "%s\t%s\t%s\n", name, path, ipkg
    }
    /^[[:space:]]*($|#)/ { next }
    /^\[custom\.all\.[A-Za-z0-9_-]+\][[:space:]]*$/ {
        emit(); name=$0; sub(/^\[custom\.all\./,"",name); sub(/\][[:space:]]*$/,"",name)
        type=path=ipkg=""; for (k in keys) delete keys[k]; next
    }
    {
        if (name == "") bad("field outside local package")
        key=$0; sub(/[[:space:]]*=.*/,"",key)
        gsub(/^[[:space:]]+|[[:space:]]+$/,"",key)
        value=$0; sub(/^[^=]*=[[:space:]]*/,"",value); sub(/[[:space:]]*$/,"",value)
        if (keys[key]++) bad("duplicate field " key " in " name)
        if (key == "packagePath" && value ~ /^(true|false)$/) next
        if (key !~ /^(type|path|ipkg)$/ || value !~ /^"[^"\\[:cntrl:]]+"$/) bad("unsupported field " $0)
        value=substr(value,2,length(value)-2)
        if (key == "type") type=value
        if (key == "path") path=value
        if (key == "ipkg") ipkg=value
    }
    END { if (!failed) { emit(); if (name == "") bad("no local packages") } }
    ' "$root/pack.toml"
}

# Command overrides are a single executable path or whitespace-separated
# wrapper/command words. No shell evaluation of environment variables.
command_words() {
    if [[ -x $1 ]]; then
        command_parts=("$1")
    else
        read -r -a command_parts <<< "$1"
    fi
    [[ ${#command_parts[@]} -gt 0 ]] || fail "Empty command"
}
