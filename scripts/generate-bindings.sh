#!/usr/bin/env bash
# Generate the C shim, Raw declarations and paired selector modules.
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

out=$root
case $# in
    0) ;;
    2) [[ $1 == --output-dir && -n $2 ]] || fail "Usage: $0 [--output-dir DIRECTORY]"; out=$2 ;;
    *) fail "Usage: $0 [--output-dir DIRECTORY]" ;;
esac
read_binding_metadata
tmp=$(mktemp -d "${TMPDIR:-/tmp}/sdl3-generate.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
inputs="$root/scripts/bindings"
header="$tmp/header"; native="$tmp/native"; raw="$tmp/raw"
events="$tmp/events"; formats="$tmp/formats"

# From a single ordered event family table, construct both selector
# directions and the native event-union extraction.
event_kind_cases= event_snapshot_cases= event_families=
event_decls= event_encode= event_decode= event_show=
tag=2; family=2; seen=" "
while IFS=$'\t' read -r names extraction || [[ -n $names ]]; do
    [[ -n $names && $names != \#* ]] || continue
    read -r -a pairs <<< "$names"
    for pair in "${pairs[@]}"; do
        constant=${pair%%:*}; ctor=${pair#*:}
        [[ $constant =~ ^[A-Z0-9_]+$ && $ctor =~ ^[A-Z][A-Za-z0-9]*$ && $seen != *" $constant "* ]] ||
            fail "Invalid or duplicate event selector: $pair"
        seen="$seen$constant "
        event_kind_cases+="case $tag: return SDL_EVENT_$constant;"$'\n    '
        event_snapshot_cases+="    case SDL_EVENT_$constant: s->tag = $tag; goto family_$family;"$'\n'
        event_decls+="  | $ctor"$'\n'
        event_encode+="eventKindTag $ctor = $tag"$'\n'
        event_decode+="decodeEventKind $tag = $ctor"$'\n'
        event_show+="  show $ctor = \"$ctor\""$'\n'
        tag=$((tag + 1))
    done
    event_families+="family_$family:"$'\n'"    s->family = $family;${extraction:+ $extraction}"$'\n    return s;\n'
    family=$((family + 1))
done < "$inputs/events.def"
((tag > 2)) || fail "Empty event selector table"
event_kind_cases=${event_kind_cases%$'\n    '}
event_snapshot_cases=${event_snapshot_cases%$'\n'}
event_families=${event_families%$'\n'}

# GPU format selectors and the permitted uncompressed transfer formats
# likewise derive from a single ordered list.
gpu_format_cases= gpu_texel_cases= gpu_decls= gpu_encode=
tag=0; seen=" "
while IFS= read -r format || [[ -n $format ]]; do
    [[ -n $format && $format != \#* ]] || continue
    [[ $format =~ ^[A-Z0-9x_]+$ && $seen != *" $format "* ]] ||
        fail "Invalid or duplicate GPU format: $format"
    seen="$seen$format "
    gpu_format_cases+="case $tag: return SDL_GPU_TEXTUREFORMAT_$format;"$'\n    '
    case $format in BC*|ASTC*|D*) ;; *) gpu_texel_cases+="    case SDL_GPU_TEXTUREFORMAT_$format:"$'\n';; esac
    if ((tag == 0)); then gpu_decls+="  = GPU_$format"$'\n'
    else gpu_decls+="  | GPU_$format"$'\n'; fi
    gpu_encode+="gpuTextureFormatTag GPU_$format = $tag"$'\n'
    tag=$((tag + 1))
done < "$inputs/gpu-formats.def"
((tag > 0)) || fail "Empty GPU selector table"
gpu_format_cases=${gpu_format_cases%$'\n    '}
gpu_texel_cases=${gpu_texel_cases%$'\n'}

# Emit the selector modules, preserving the exact original whitespace.
while IFS= read -r line || [[ -n $line ]]; do
    case $line in
        @EVENT_DECLS@) printf '%s' "$event_decls" ;;
        @EVENT_ENCODE@) printf '%s' "$event_encode" ;;
        @EVENT_DECODE@) printf '%s' "$event_decode" ;;
        @EVENT_SHOW@) printf '%s' "$event_show" ;;
        *) printf '%s\n' "$line" ;;
    esac
done < "$inputs/event-kinds.idr.in" > "$events"
while IFS= read -r line || [[ -n $line ]]; do
    case $line in
        @GPU_DECLS@) printf '%s' "$gpu_decls" ;;
        @GPU_ENCODE@) printf '%s' "$gpu_encode" ;;
        *) printf '%s\n' "$line" ;;
    esac
done < "$inputs/gpu-formats.idr.in" > "$formats"

cat "$inputs/header.in" > "$header"
cat "$inputs/preamble.c" > "$native"
for bridge in callback thread async platform remaining; do
    printf '\n' >> "$native"
    cat "$root/scripts/$bridge-bridge.c" >> "$native"
    printf '\n' >> "$native"
done
cat "$inputs/raw.in" > "$raw"

# Translate the shim's fixed-width C ABI into Idris2 primitive types.
idris_type() {
    case $1 in
        uint8_t) type=Bits8 ;;
        uint32_t) type=Bits32 ;;
        uint64_t) type=Bits64 ;;
        int64_t) type=Int64 ;;
        double) type=Double ;;
        'void *') type=AnyPtr ;;
        'const char *') type=String ;;
        'char *') type='Ptr String' ;;
        void) type='()' ;;
        *) fail "Unknown C ABI type: $1" ;;
    esac
}
exec 3>>"$header" 4>>"$native" 5>>"$raw"
seen=" "
while IFS=$'\t' read -r marker name ret args doc || [[ -n $marker ]]; do
    [[ -n $marker && $marker != \#* ]] || continue
    [[ $marker == @binding && $name =~ ^[A-Za-z][A-Za-z0-9_]*$ &&
       -n $ret && -n $args && -n $doc && $seen != *" $name "* ]] ||
        fail "Invalid or duplicate wrapper: $name"
    seen="$seen$name "
    signature="$ret idris_sdl3_$name($args)"
    ty=
    if [[ $args != void ]]; then
        IFS=',' read -r -a operands <<< "$args"
        for operand in "${operands[@]}"; do
            operand=${operand# }
            arg=${operand##* }; ctype=${operand% *}
            [[ $arg =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || fail "Invalid argument: $operand"
            idris_type "$ctype"
            if [[ $name == freeString ]]; then type='Ptr String'; fi
            ty+="${type} -> "
        done
    fi
    idris_type "$ret"
    [[ $type != *' '* ]] || type="($type)"
    ty+="PrimIO $type"
    body=; ended=0
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line == @end ]]; then ended=1; break; fi
        [[ $line != @binding$'\t'* ]] || fail "Missing @end for $name"
        case $line in
            *@EVENT_KIND_CASES@*) line=${line//@EVENT_KIND_CASES@/"$event_kind_cases"} ;;
            @EVENT_SNAPSHOT_CASES@) line=$event_snapshot_cases ;;
            @EVENT_FAMILIES@) line=$event_families ;;
            *@GPU_FORMAT_CASES@*) line=${line//@GPU_FORMAT_CASES@/"$gpu_format_cases"} ;;
            @GPU_TEXEL_CASES@) line=$gpu_texel_cases ;;
        esac
        body+="$line"$'\n'
    done
    [[ $ended == 1 && -n $body ]] || fail "Missing C body or @end for $name"
    printf '\n%s;' "$signature" >&3
    printf '\n%s\n{\n    %s\n}\n' "$signature" "${body%$'\n'}" >&4
    printf '\n||| %s\n|||\nexport\n%%foreign "C:idris_sdl3_%s,libsdl3-idris"\nprim__%s : %s\n' \
        "$doc" "$name" "$name" "$ty" >&5
done < "$inputs/wrappers.def"
exec 3>&- 4>&- 5>&-
cat "$inputs/callback-tail.h" >> "$header"
cat "$inputs/callback-tail.c" >> "$native"
cat "$inputs/callback-tail.idr.in" >> "$raw"

# The fingerprint input is intentionally identical to the previous
# release: six length-prefixed byte strings (metadata and five outputs),
# using an eight-byte big-endian length before each component.
canonical_release > "$tmp/release"
fingerprint_bytes() {
    local component length encoded bytes i
    for component in "$tmp/release" "$header" "$native" "$raw" "$events" "$formats"; do
        length=$(wc -c < "$component")
        printf -v encoded '%016x' "$length"
        bytes=
        for ((i=0; i<16; i+=2)); do bytes+="\\x${encoded:i:2}"; done
        printf '%b' "$bytes"
        cat "$component"
    done
}
digest=$(fingerprint_bytes | sha256)
fingerprint=${digest:0:16}
[[ $fingerprint =~ ^[0-9a-f]{16}$ ]] || fail "Invalid SHA-256 digest"
decimal=$(printf '%u' "0x$fingerprint")

mkdir -p "$out/src/SDL3/Events" "$out/src/SDL3/GPU" "$out/support"
# Files are staged in the temporary tree and only emitted after generation.
awk -v fingerprint="$fingerprint" -v min="$minimum_sdl_code" -v max="$maximum_sdl_code_exclusive" '
    { print }
    /^#define SDL3_IDRIS_H$/ {
        print "#define IDRIS_SDL3_ABI_FINGERPRINT UINT64_C(0x" fingerprint ")"
        print "#define IDRIS_SDL3_MIN_VERSION " min
        print "#define IDRIS_SDL3_MAX_VERSION_EXCLUSIVE " max
    }
' "$header" > "$out/support/sdl3-idris.h"
cat "$raw" > "$out/src/SDL3/Raw.idr"
cat >> "$out/src/SDL3/Raw.idr" <<RAW

||| Identifies the matching generated native shim and selector tables.
|||
export
expectedShimABIFingerprint : Bits64
expectedShimABIFingerprint = $decimal

||| Release label independent of Idris package version syntax.
|||
export
generatedReleaseLabel : String
generatedReleaseLabel = "$release"

||| Numeric package version used by Pack.
|||
export
generatedPackageVersion : String
generatedPackageVersion = "$package_version"

||| Minimum encoded SDL version for this release.
|||
export
generatedMinimumSDLVersion : Bits32
generatedMinimumSDLVersion = $minimum_sdl_code

||| Exclusive maximum encoded SDL version for this release.
|||
export
generatedMaximumSDLVersion : Bits32
generatedMaximumSDLVersion = $maximum_sdl_code_exclusive
RAW
cp "$native" "$out/support/sdl3-idris.c"
cp "$events" "$out/src/SDL3/Events/Kinds.idr"
cp "$formats" "$out/src/SDL3/GPU/Formats.idr"
