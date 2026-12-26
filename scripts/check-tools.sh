#!/usr/bin/env bash
# SDL-independent regression tests for the development tooling.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"
[[ $# == 0 ]] || fail "Usage: $0"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sdl3-tools.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
command_words "${CC:-cc}"
compiler=("${command_parts[@]}")

# Test the actual dynamic loader against a synthetic library with exactly
# the expected exported symbols. No SDL installation is needed.
header="$root/support/sdl3-idris.h"
hex=$(sed -n 's/^#define IDRIS_SDL3_ABI_FINGERPRINT UINT64_C(\(0x[0-9a-f]*\))$/\1/p' "$header")
[[ $hex =~ ^0x[0-9a-f]{16}$ ]] || fail "Missing fingerprint"
case $(uname -s) in
    Darwin) shared=(-dynamiclib); extension=dylib ;;
    Linux) shared=(-shared -fPIC); extension=so ;;
    *) fail "Unsupported test platform" ;;
esac
fixture="$tmp/fixture.$extension"
{
    printf '#include <stdint.h>\n'
    printf 'uint64_t idris_sdl3_shimABIFingerprint(void) { return UINT64_C(%s)%s; }\n' "$hex" ' + WRONG_IDENTITY'
    printf 'uint32_t idris_sdl3_compiledVersion(void) { return %s; }\n' "$minimum_sdl_code"
    printf 'uint32_t idris_sdl3_runtimeVersion(void) { return RUNTIME_VERSION; }\n'
    sed -n 's/^.* \(idris_sdl3_[A-Za-z0-9_]*\)(.*);$/\1/p' "$header" |
        awk '!/idris_sdl3_(shimABIFingerprint|compiledVersion|runtimeVersion|echoSigned)$/ {
            print "void " $0 "(void) {}"
        }'
    printf '#ifndef MISSING_EXPORT\nvoid idris_sdl3_echoSigned(void) {}\n#endif\n'
} > "$tmp/fixture.c"
build_fixture() {
    "${compiler[@]}" -std=c11 -Wall -Wextra -Wpedantic -Werror "${shared[@]}" \
        "$@" "$tmp/fixture.c" -o "$fixture"
}
reject_fixture() {
    local diagnostic=$1
    if "$root/scripts/check-native-abi.sh" "$fixture" > "$tmp/diagnostic" 2>&1; then
        fail "ABI checker accepted a deliberately invalid fixture"
    fi
    grep -q "$diagnostic" "$tmp/diagnostic" || { cat "$tmp/diagnostic" >&2; fail "Unexpected ABI diagnostic"; }
}
build_fixture -DWRONG_IDENTITY=0 -DRUNTIME_VERSION="$minimum_sdl_code"
"$root/scripts/check-native-abi.sh" "$fixture"
build_fixture -DWRONG_IDENTITY=1 -DRUNTIME_VERSION="$minimum_sdl_code"
reject_fixture 'Native fingerprint mismatch'
build_fixture -DWRONG_IDENTITY=0 -DRUNTIME_VERSION="$((minimum_sdl_code - 1))"
reject_fixture 'SDL version mismatch'
build_fixture -DWRONG_IDENTITY=0 -DRUNTIME_VERSION="$minimum_sdl_code" -DMISSING_EXPORT
reject_fixture 'Native export mismatch'
echo "PASS: native ABI checker accepts matching exports and rejects incompatible fixtures"

# Check successful and failing commands, a normal timeout, and a stubborn
# descendant that ignores SIGTERM. Both ordinary and forced timeouts
# are failures even if the group needs SIGKILL.
status=0
"$root/scripts/run-with-timeout.sh" 5 bash -c 'exit 7' || status=$?
[[ $status == 7 ]] || fail "Child exit status not preserved"
status=0
"$root/scripts/run-with-timeout.sh" 1 bash -c 'sleep 30 & wait' || status=$?
[[ $status == 124 ]] || fail "Ordinary deadline not enforced"
status=0
"$root/scripts/run-with-timeout.sh" 1 bash -c \
    'trap "" TERM; sleep 30 & printf "%s\n" "$!" > "$1"; wait' bash "$tmp/descendant" || status=$?
[[ $status == 137 || $status == 124 ]] || fail "Forced deadline not enforced"
[[ -s "$tmp/descendant" ]] || fail "The descendant fixture did not start"
pid=$(cat "$tmp/descendant")
for attempt in 1 2 3 4 5; do
    # A zombie is already dead, although some CI process supervisors
    # do not immediately reap orphaned children.
    state=$(ps -o stat= -p "$pid" 2>/dev/null | awk '{print $1}' || :)
    [[ -n $state && $state != Z* ]] || break
    sleep 0.1
done
[[ -z $state || $state == Z* ]] || fail "A timed-out descendant is still alive"
echo "PASS: bounded process-group execution"

# Check example discovery without requiring Pack or compiling against SDL.
cat > "$tmp/pack-fixture" <<'PACK'
#!/usr/bin/env bash
set -eu
[[ $# == 2 && $1 == typecheck && -f $2 ]]
printf '%s\n' "$2" >> "$PACK_FIXTURE_LOG"
PACK
chmod +x "$tmp/pack-fixture"
export PACK_FIXTURE_LOG="$tmp/pack-log"
PACK="$tmp/pack-fixture" "$root/scripts/check-examples.sh"
local_packages > "$tmp/packages"
awk -F '\t' '$1 ~ /-example$/ || $1=="sdl3-profile" { print $3 }' "$tmp/packages" > "$tmp/expected-pack-log"
diff -u "$tmp/expected-pack-log" "$PACK_FIXTURE_LOG" || fail "Example discovery mismatch"
echo "PASS: all registered examples and profile discovered"

# Verify that the source checker detects generated drift without altering it.
# A minimal independent checkout is sufficient for this negative test.
mkdir -p "$tmp/tree/support" "$tmp/tree/docs"
cp -R "$root/scripts" "$root/src" "$tmp/tree/"
cp "$root/sdl3.ipkg" "$tmp/tree/"
cp "$root/support/sdl3-idris.c" "$root/support/sdl3-idris.h" "$tmp/tree/support/"
printf '\n-- Intentional regression fixture\n' >> "$tmp/tree/src/SDL3/Raw.idr"
cp "$tmp/tree/src/SDL3/Raw.idr" "$tmp/drifted"
if "$tmp/tree/scripts/check-source.sh" > "$tmp/diagnostic" 2>&1; then
    fail "Source checker accepted generated drift"
fi
grep -q 'Generated files drifted' "$tmp/diagnostic" || { cat "$tmp/diagnostic" >&2; fail "Unexpected drift diagnostic"; }
cmp "$tmp/drifted" "$tmp/tree/src/SDL3/Raw.idr" || fail "Source verification modified drifted file"
echo "PASS: source verification is read-only on generated drift"

# The package file is the sole source of the numeric version. Verify
# generation with changed and invalid metadata in the independent tree.
fixture_version=9.876.543
if [[ $(ipkg_field "$root/sdl3.ipkg" version) == "$fixture_version" ]]; then
    fixture_version=9.876.544
fi
cp "$tmp/tree/sdl3.ipkg" "$tmp/original-ipkg"
awk -v version="$fixture_version" '
    /^version[[:space:]]*=/ { print "version = " version; next }
    { print }
' "$tmp/original-ipkg" > "$tmp/tree/sdl3.ipkg"
"$tmp/tree/scripts/generate-bindings.sh" --output-dir "$tmp/versioned"
grep -Fxq "generatedPackageVersion = \"$fixture_version\"" "$tmp/versioned/src/SDL3/Raw.idr" ||
    fail "Package version did not reach Idris2"
grep -Fxq "generatedReleaseLabel = \"$fixture_version\"" "$tmp/versioned/src/SDL3/Raw.idr" ||
    fail "Release label did not follow package version"
if grep -q "IDRIS_SDL3_ABI_FINGERPRINT UINT64_C($hex)" "$tmp/versioned/support/sdl3-idris.h"; then
    fail "Package version edit did not change the ABI fingerprint"
fi
printf '\nversion = 1.2.3\n' >> "$tmp/tree/sdl3.ipkg"
if "$tmp/tree/scripts/generate-bindings.sh" --output-dir "$tmp/invalid" > "$tmp/diagnostic" 2>&1; then
    fail "Generator accepted duplicate package versions"
fi
grep -q 'Unable to read a unique version' "$tmp/diagnostic" ||
    { cat "$tmp/diagnostic" >&2; fail "Unexpected package version diagnostic"; }
awk '!/^version[[:space:]]*=/' "$tmp/original-ipkg" > "$tmp/tree/sdl3.ipkg"
if "$tmp/tree/scripts/generate-bindings.sh" --output-dir "$tmp/invalid" > "$tmp/diagnostic" 2>&1; then
    fail "Generator accepted a missing package version"
fi
grep -q 'Invalid or missing numeric package version' "$tmp/diagnostic" ||
    { cat "$tmp/diagnostic" >&2; fail "Unexpected package version diagnostic"; }
cp "$tmp/original-ipkg" "$tmp/tree/sdl3.ipkg"
echo "PASS: binding metadata follows sdl3.ipkg and rejects missing or duplicate versions"

# The paired event/GPU tables must change both sides of the FFI together.
# Regeneration takes its inputs from the copied tree, not the live checkout.
printf '\nTEST_TOOL_FORMAT\n' >> "$tmp/tree/scripts/bindings/gpu-formats.def"
"$tmp/tree/scripts/generate-bindings.sh" --output-dir "$tmp/changed"
grep -q 'SDL_GPU_TEXTUREFORMAT_TEST_TOOL_FORMAT' "$tmp/changed/support/sdl3-idris.c" ||
    fail "GPU selector edit did not reach the native shim"
grep -q 'GPU_TEST_TOOL_FORMAT' "$tmp/changed/src/SDL3/GPU/Formats.idr" ||
    fail "GPU selector edit did not reach Idris2"
if grep -q "IDRIS_SDL3_ABI_FINGERPRINT UINT64_C($hex)" "$tmp/changed/support/sdl3-idris.h"; then
    fail "Selector edit did not change the ABI fingerprint"
fi
echo "PASS: selector changes reach both generated layers and change the fingerprint"
