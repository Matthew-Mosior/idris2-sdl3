#!/usr/bin/env bash
# Non-mutating binding, package and managed API verification.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

update=0
case $# in
    0) ;;
    1) [[ $1 == --update-core-api ]] || fail "Usage: $0 [--update-core-api]"; update=1 ;;
    *) fail "Usage: $0 [--update-core-api]" ;;
esac
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sdl3-verify.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
read_release

ipkg_field() {
    awk -v key="$2" '
        $0 ~ "^" key "[[:space:]]*=" {
            sub(/^[^=]*=[[:space:]]*/,""); sub(/[[:space:]]*$/,"")
            sub(/^"/,""); sub(/"$/,""); print
            if (++n > 1) exit 1
        }
    ' "$1"
}

[[ $(ipkg_field "$root/sdl3.ipkg" version) == "$package_version" ]] ||
    fail "Release and package versions disagree"
[[ $minimum_sdl_code == 3004000 && $maximum_sdl_code_exclusive == 4000000 ]] ||
    fail "Review the release compatibility policy before changing SDL bounds"

"$root/scripts/generate-bindings.sh" --output-dir "$tmp/generated"
drift=""
for path in src/SDL3/Raw.idr support/sdl3-idris.c support/sdl3-idris.h \
            src/SDL3/Events/Kinds.idr src/SDL3/GPU/Formats.idr; do
    cmp -s "$root/$path" "$tmp/generated/$path" || drift+=" $path"
done
[[ -z $drift ]] || fail "Generated files drifted:$drift"

raw="$root/src/SDL3/Raw.idr"
header="$root/support/sdl3-idris.h"
native="$root/support/sdl3-idris.c"
# Extract complete declaration lines, not only symbol names, including
# the synchronous C function-pointer callback arguments.
sed -n 's/^%foreign "C:\(idris_sdl3_[A-Za-z0-9_]*\),libsdl3-idris".*$/\1/p' "$raw" |
    sort > "$tmp/ffi"
awk '/^[^[:space:]].*idris_sdl3_[A-Za-z0-9_]+\(.*\);$/ {
    sub(/;$/,""); gsub(/[[:space:]]+/," "); print
}' "$header" | sort > "$tmp/header-signatures"
awk '$0 == "{" && prev ~ /^[^[:space:]].*idris_sdl3_[A-Za-z0-9_]+\(.*\)$/ {
    gsub(/[[:space:]]+/," ",prev); print prev
} { prev=$0 }' "$native" | sort > "$tmp/native-signatures"
sed -n 's/^.* \(idris_sdl3_[A-Za-z0-9_]*\)(.*$/\1/p' "$tmp/header-signatures" |
    sort > "$tmp/header-names"
[[ -s "$tmp/ffi" && -s "$tmp/header-names" ]] || fail "Empty FFI manifest"
[[ -z $(uniq -d "$tmp/ffi") ]] || fail "Duplicate Idris foreign name"
[[ -z $(uniq -d "$tmp/header-names") ]] || fail "Duplicate native declaration"
diff -u "$tmp/ffi" "$tmp/header-names" || fail "Idris/header FFI mismatch"
diff -u "$tmp/header-signatures" "$tmp/native-signatures" ||
    fail "Native header and implementation signatures disagree"

hex=$(sed -n 's/^#define IDRIS_SDL3_ABI_FINGERPRINT UINT64_C(\(0x[0-9a-f]*\))$/\1/p' "$header")
expected=$(sed -n 's/^expectedShimABIFingerprint = \([0-9]*\)$/\1/p' "$raw")
[[ $hex =~ ^0x[0-9a-f]{16}$ && $(printf '%u' "$hex") == "$expected" ]] ||
    fail "Native ABI identity disagrees"

module_name() {
    local rel=${1#"$2"/} expected actual
    expected=${rel%.idr}; expected=${expected//\//.}
    actual=$(sed -n 's/^module \([A-Za-z0-9_.]*\)$/\1/p' "$1")
    [[ -n $actual && $actual == "$expected" ]] || fail "Incorrect module path: $1"
    printf '%s\n' "$actual"
}

check_package() {
    local ipkg=$1 name=$2 source main executable file declared
    declared=$(sed -n 's/^package[[:space:]][[:space:]]*\([^[:space:]]*\).*$/\1/p' "$ipkg")
    [[ $declared == "$name" ]] || fail "Package name: $ipkg"
    source=$(ipkg_field "$ipkg" sourcedir)
    [[ -n $source && -d "$(dirname "$ipkg")/$source" ]] || fail "Missing sourcedir: $ipkg"
    source="$(dirname "$ipkg")/$source"
    # Read the modules list, including indented continuations.
    awk '
        function emit(line, i,n,items,x) {
            n=split(line,items,",")
            for (i=1;i<=n;i++) {
                x=items[i]; gsub(/^[[:space:]]+|[[:space:]]+$/,"",x)
                if (x!="") print x
            }
        }
        /^modules[[:space:]]*=/ { sub(/^[^=]*=/,""); active=1; emit($0); next }
        active && /^[[:space:]]+/ { emit($0); next }
        active { active=0 }
    ' "$ipkg" > "$tmp/listed"
    main=$(ipkg_field "$ipkg" main)
    if [[ -n $main ]]; then
        executable=$(ipkg_field "$ipkg" executable)
        [[ $executable == "$name" ]] || fail "Executable does not match package name: $ipkg"
        printf '%s\n' "$main" >> "$tmp/listed"
    fi
    sort "$tmp/listed" > "$tmp/listed-sorted"
    [[ -z $(uniq -d "$tmp/listed-sorted") ]] || fail "Duplicate listed module: $ipkg"
    find "$source" -type f -name '*.idr' -print > "$tmp/package-paths"
    : > "$tmp/actual"
    while IFS= read -r file; do module_name "$file" "$source" >> "$tmp/actual"; done < "$tmp/package-paths"
    sort "$tmp/actual" > "$tmp/actual-sorted"
    diff -u "$tmp/listed-sorted" "$tmp/actual-sorted" || fail "Package modules differ: $ipkg"
    package_count=$(wc -l < "$tmp/actual")
}

local_packages > "$tmp/packages"
library_count= test_count= package_total=0
while IFS=$'\t' read -r name path ipkg; do
    file="$root/$path/$ipkg"
    [[ -f $file ]] || fail "Missing local package: $file"
    check_package "$file" "$name"
    case $name in sdl3) library_count=$package_count ;; sdl3-test) test_count=$package_count ;; esac
    package_total=$((package_total + 1))
done < "$tmp/packages"
[[ -n $library_count && -n $test_count ]] || fail "Missing required package"

# Keep the project's declaration-oriented API inventory format equivalent
# to the original snapshot. It is not a general Idris parser.
printf '%s\n' \
    '# Core managed API declarations (generated by scripts/check-source.sh)' \
    '# Raw/Internal excluded; unsafe entry points are listed but not stable.' \
    '# Change only by intentional --update-core-api and review the diff.' > "$tmp/inventory"
find "$root/src" -type f -name '*.idr' -print |
    awk '{ key=$0; gsub(/\//,"!",key); print key "\t" $0 }' | sort | cut -f2- > "$tmp/sources"
declarations=0
while IFS= read -r file; do
    awk '
        /^\|\|\|/ && /;/ { print "FAIL: Semicolon in documentation: " FILENAME ":" FNR > "/dev/stderr"; exit 1 }
        /^$/ && prev_blank { print "FAIL: Extra blank line: " FILENAME ":" FNR > "/dev/stderr"; exit 1 }
        { prev_blank=($0=="") }
    ' "$file"
    case $file in "$root/src/SDL3/Internal/"*|"$root/src/SDL3/Raw.idr") continue ;; esac
    name=$(module_name "$file" "$root/src")
    printf '\n[%s]\n' "$name" >> "$tmp/inventory"
    awk '
        function normalize(s) { gsub(/[[:space:]]+/," ",s); sub(/^ /,"",s); sub(/ $/,"",s); return s }
        { lines[NR]=$0; if ($0 ~ /^import public /) print }
        END {
            for (i=1;i<=NR;i++) {
                if (lines[i] !~ /^(public )?export( covering| total| partial)?$/) continue
                visibility=lines[i]; j=i+1
                while (lines[j] ~ /^(covering|total|partial)$/) { visibility=visibility " " lines[j]; j++ }
                if (j>NR || lines[j]=="") { print "FAIL: Missing declaration after " FILENAME ":" i > "/dev/stderr"; exit 1 }
                first=lines[j]; block=first
                for (k=j+1;k<=NR && lines[k] ~ /^[ \t]/;k++) {
                    if (lines[k] !~ /^[ \t]*\|\|\|/) block=block " " lines[k]
                }
                decl=normalize(block)
                if (first ~ /^(data|record) /) {
                    if (visibility !~ /^public /) sub(/ = .*| where( |$).*/,"",decl)
                } else if (first ~ / where$/) decl=normalize(first)
                else if (decl !~ /:/) { print "FAIL: Unrecognized exported form " FILENAME ":" j > "/dev/stderr"; exit 1 }
                print visibility " " decl
            }
        }
    ' "$file" >> "$tmp/inventory"
done < "$tmp/sources"
declarations=$(grep -cE '^(public )?export( |$)' "$tmp/inventory")
snapshot="$root/docs/CoreAPI.txt"
if ((update)); then
    cp "$tmp/inventory" "$snapshot"
else
    [[ -f $snapshot ]] || fail "Missing reviewed Core API snapshot"
    if ! cmp -s "$snapshot" "$tmp/inventory"; then
        diff -u "$snapshot" "$tmp/inventory" > "$tmp/api-diff" || :
        head -60 "$tmp/api-diff" >&2
        fail "Core API changed; review before refreshing the inventory"
    fi
fi
printf 'PASS: %d FFI symbols, %d library modules, %d test modules, %d managed declarations, %d local packages, reproducible generated sources\n' \
    "$(wc -l < "$tmp/ffi")" "$library_count" "$test_count" "$declarations" "$package_total"
