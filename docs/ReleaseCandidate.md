# Core 1.0 release candidate

The first candidate is **1.0.0-rc.1**. The Idris2 package uses **0.99.0**
because package versions are numeric; 1.0.0 is reserved for the final release.
The release manifest provides the version and compatibility policy used by the
binding generator. Neither a Git tag nor a published Pack release is implied.

## Compatibility contract

- SDL 3.4.0 or later within major version 3 is required. The installed SDL
  runtime must be at least as new as the headers used to compile the shim,
  including the patch number. Rebuild against the oldest supported headers
  for binaries intended to run against older compatible SDL releases.
- The native shim is private to the matching Idris2 build. Its generated
  64-bit identity detects incompatible or stale shim sources and is checked
  by `prepareMain` and `withSDL`. It is not a security signature, nor can
  it prevent the dynamic loader from reporting a missing symbol first.
- The public managed modules, including their exported types, form the
  candidate source API. The generated declaration inventory
  [CoreAPI.txt](CoreAPI.txt) detects changes to public signatures,
  constructors, public imports and instance heads. It is not a formal
  semantic compatibility proof or an inventory of all SDL entry points.
- Raw, Internal and explicitly unsafe interop operations are not part of
  the stable managed contract. They may change with the native ABI.
- Core 1.0 is not a claim of full SDL coverage. Unsupported operations and
  hardware or platform limitations remain in [APICoverage.md](APICoverage.md).
- Main-thread affinity, checked aliases and deterministic cleanup on
  returned errors remain the ownership model. Arbitrary runtime exceptions,
  forced cancellation and misuse of raw pointers are outside its guarantees.

## Release checks

From the checkout root:

| Command | Purpose |
| --- | --- |
| `make verify` | Read-only reproducibility, declaration inventory, package manifests and paired FFI signatures |
| `make check-mocks` | Five standalone native bridge tests, with compiler warnings treated as errors |
| `make check-sanitizers` | The same fixtures under ASan and UBSan; not full SDL leak testing |
| `make check-tools` | Synthetic ABI, timeout, example discovery and source drift checks |
| `make native-check` | Build the shim and verify every native export, identity and linked SDL version |
| `make test` | Bounded C and Idris integration suites |
| `make check-examples` | Typecheck every registered example and profiling package |
| `make release-check` | Run the above gates in order |

Regenerate bindings explicitly with `bash scripts/generate-bindings.sh`.
For a deliberate reviewed change to the managed declaration inventory, use
`bash scripts/check-source.sh --update-core-api`. Normal verification
must not modify the tracked sources. Bash 3.2+ and standard Unix
utilities are required for these tools.
The binding manifest and selector tables are in `scripts/bindings/`.
Bounded test execution uses GNU coreutils (`timeout` or `gtimeout`).
The native ABI checker uses `nm` and the existing C compiler to
build a small dynamic-library probe.

CI is configured for Linux and macOS, checking both the minimum SDL release
and SDL 3.4.18. The Idris job selects the nightly-261223 Pack collection;
its container tag is still floating. The dummy audio/video drivers are
appropriate for headless tests, but GPU and physical-device tests may skip.
The test process deadline is not a substitute for an application-level
cancellation or timeout policy.

## Promotion to 1.0.0

- All release gates pass in a clean Linux and macOS checkout, including a
  fresh Pack install and execution of the linked Idris test program.
- Test a real desktop window and renderer; exercise physical input and
  audio devices, filesystem/storage persistence and asynchronous shutdown.
- Exercise GPU render, transfer, graphics and compute passes on a supported
  backend. Confirm any skipped tests and platform-specific limitations.
- Review all intentional public API changes and update documentation.
- Set the final release and package versions, regenerate the bindings,
  review the generated inventory, and repeat the release gates.
- Tag and publish the final version only after the checklist is satisfied.

See [Validation.md](Validation.md) for subsystem test coverage, recorded
verification results and platform-specific validation requirements.
