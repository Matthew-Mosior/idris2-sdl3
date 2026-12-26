# Binding generator inputs

These are the hand-maintained inputs to `../generate-bindings.sh`.
The generator requires Bash and standard Unix utilities, not SDL
headers or the Idris2 compiler. The generated C source, C header and
Idris2 declarations remain committed to the repository.

## Wrapper records

`wrappers.def` contains one record for each fixed-width FFI primitive:

```text
@binding<TAB>name<TAB>return-type<TAB>arguments<TAB>documentation
literal C function body
@end
```

Use actual tab characters in the header. The arguments field contains
comma-separated C type/name pairs (or `void` for no parameters).
The generator derives the C declaration and the Idris2 `PrimIO`
signature from the same types. Supported types are `uint8_t`,
`uint32_t`, `uint64_t`, `int64_t`, `double`, `void *`,
`const char *`, `char *` and `void`. As in the original ABI,
`freeString` accepts `Ptr String` in Idris instead of `String`.

The body is literal C, not an evaluated shell string. Preserve wrapper
order and indentation. The three synchronous function-pointer
callbacks are declared in `callback-tail.h`, `callback-tail.c` and
`callback-tail.idr.in` because their signatures do not fit the simple
scalar ABI mapping.

## Coupled selectors

- `events.def`: each row contains space-separated
  `SDL_CONSTANT:IdrisConstructor` pairs, followed by a tab and the
  event family's optional C snapshot extraction. Row order assigns
  family tags and pair order assigns event tags, starting at 2.
  The event-kind C switch, snapshot dispatch and Idris2 conversions
  share this table.
- `gpu-formats.def`: one SDL GPU texture format suffix per line,
  ordered by zero-based managed tag. The C format selector,
  uncompressed color transfer cases and Idris2 format constructors
  share this list.

Selector placeholders in the wrapper bodies and Idris2 templates are
expanded by the generator. Do not reorder existing selectors without
reviewing source compatibility and the native ABI.

## Other inputs

The C and Idris2 preamble and callback-tail templates are combined
with the existing native bridge implementations in `scripts/`.
The numeric package version comes from `sdl3.ipkg`. The shared Bash
helper `scripts/common.sh` defines SDL compatibility bounds and derives
the release label, preserving the historical 0.99.0 candidate label.
No separate release metadata file is required. The development checks
read the project's local-package subset of Pack's TOML configuration
and reject unsupported fields rather than silently ignoring packages.
Canonical metadata and all five pre-fingerprint output streams
contribute to the existing length-prefixed SHA-256 identity.

From the repository root:

```sh
bash scripts/generate-bindings.sh
make verify
```

To regenerate without touching tracked sources, supply a separate
output directory:

```sh
bash scripts/generate-bindings.sh --output-dir /tmp/sdl3-generated
```

Review changes in both the manifest and generated files. Only after an
intentional, reviewed public API change, refresh the declaration inventory:

```sh
bash scripts/check-source.sh --update-core-api
```

`make check-tools` exercises the native ABI checker, deadlines, example
enumeration and non-mutating drift detection without requiring SDL.
