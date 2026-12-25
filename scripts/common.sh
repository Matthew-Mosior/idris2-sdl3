#!/usr/bin/env bash
# Shared helpers for the development tools. Compatible with Bash 3.2.
set -euo pipefail
export LC_ALL=C

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

# release.json is an intentionally flat manifest, with one field per line.
# Reject unexpected syntax, keys, duplicates and invalid numeric values.
read_release() {
    local line key value comma seen=" " state=0
    local field='^[[:space:]]*"([a-z_]+)"[[:space:]]*:[[:space:]]*("[A-Za-z0-9._+-]+"|[0-9]+)[[:space:]]*(,?)[[:space:]]*$'
    while IFS= read -r line || [[ -n $line ]]; do
        case $state in
            0) [[ $line == '{' ]] || fail "Invalid release manifest opening"; state=1 ;;
            1)
                [[ $line =~ $field ]] || fail "Invalid release manifest field: $line"
                key=${BASH_REMATCH[1]}; value=${BASH_REMATCH[2]}; comma=${BASH_REMATCH[3]}
                [[ $seen != *" $key "* ]] || fail "Duplicate release field: $key"
                seen="$seen$key "
                case $key in
                    release) [[ $value == \"*\" ]] || fail "Invalid release label"; release=${value:1:${#value}-2} ;;
                    package_version) [[ $value == \"*\" ]] || fail "Invalid package version"; package_version=${value:1:${#value}-2} ;;
                    status) [[ $value == \"*\" ]] || fail "Invalid status"; release_status=${value:1:${#value}-2} ;;
                    minimum_sdl_code) [[ $value =~ ^[1-9][0-9]*$ ]] || fail "Invalid minimum SDL"; minimum_sdl_code=$value ;;
                    maximum_sdl_code_exclusive) [[ $value =~ ^[1-9][0-9]*$ ]] || fail "Invalid maximum SDL"; maximum_sdl_code_exclusive=$value ;;
                    *) fail "Unknown release field: $key" ;;
                esac
                [[ $comma == , ]] || state=2
                ;;
            2) [[ $line == '}' ]] || fail "Invalid release manifest closing"; state=3 ;;
            *) fail "Unexpected content after release manifest" ;;
        esac
    done < "$root/release.json"
    [[ $state == 3 && $seen == *" release "* && $seen == *" package_version "* &&
       $seen == *" status "* && $seen == *" minimum_sdl_code "* &&
       $seen == *" maximum_sdl_code_exclusive "* ]] || fail "Incomplete release manifest"
    [[ $package_version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid numeric package version"
}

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
