# Validation and test coverage

This document describes the available checks by subsystem and records the
results obtained in the development environment. Test inclusion and source
typechecking do not imply that a native integration test has run against
SDL. Mock fixtures validate the bridge and managed behavior, not SDL itself.

## Source and build verification

- Read-only generation and source verification passed for 862 FFI symbols,
  63 Idris2 library modules, 17 integration test modules, 1164 managed
  declarations and 19 local Pack packages.
- All five generated binding source files reproduce their checked-in bytes,
  including the 64-bit native shim fingerprint. The declaration inventory
  is checked independently.
- Idris2 0.8.0 with ref1: all library and integration test modules,
  all 16 examples and the profiling package typechecked with Chez.
- All five standalone native bridge fixtures passed with strict compiler
  warnings and with AddressSanitizer and UndefinedBehaviorSanitizer
  (leak detection disabled).

## Running the checks

From the repository root:

| Command | Verification |
| --- | --- |
| `make verify` | Read-only source and generated API consistency |
| `make check-mocks` | Standalone native bridge fixtures |
| `make check-sanitizers` | Bridge fixtures with ASan and UBSan |
| `make check-tools` | Development tooling regression checks |
| `make native-check` | Native build, exports, identity and SDL version |
| `make test` | Bounded native C and managed Idris integration tests |
| `make check-examples` | Registered example and profiling packages |
| `make release-check` | All release gates |

Use SDL's dummy audio and video backends for headless integration checks.
Set `SDL3_TEST_GPU=1` on a compatible desktop to require the GPU hardware
path rather than allowing it to skip. See [ReleaseCandidate.md](ReleaseCandidate.md)
for the broader compatibility and release requirements.

## Subsystem test coverage

The following describes integration scenarios and independently executed
probes. Where a test used a mock or standalone fixture, that distinction
is explicit.

### Windows and displays

- Native C and Idris2 tests exercise hidden-window and display queries.
- Compositor behavior, asynchronous window changes, exclusive fullscreen,
  high-DPI behavior and rendering remain unverified on real desktop hardware.

### Rendering and textures

- Integration tests exercise renderers and texture lifetimes, drawing,
  transfers and coordinate state using the dummy video driver.

### Surfaces and pixels

- Native C and Idris2 test suites include surface/palette lifetime checks,
  bounds, padded row copies, pixel format conversion, and rendered pixel
  readback assertions.

### Events and input

- Native and high-level tests cover user-event registration, queue counts,
  nondestructive peeking, selective removal, signed payloads, event
  enabling, timed waits, bounded polling, dispatch failure, and loop exit.
  Native tests additionally cover keyboard, subpixel mouse and copied text.

### Joysticks, gamepads and other devices

- Native and Idris2 test suites include virtual joystick and gamepad
  state, signed axis values, bounds, hats, ball deltas, extended
  virtual touchpad and sensor samples. Idris2 tests also cover typed
  axis events, escaped aliases, detach after failure and subsystem
  reference release.

### Audio

- Native and Idris2 checks exercise audio format conversion, buffer
  bounds, stream queue state, gain and ratio, WAV decoding, and logical
  playback and recording device scopes using the dummy audio backend.

### GPU devices and swapchains

- Native and Idris2 tests include hardware-independent selectors and
  a GPU device/swapchain path when a compatible desktop backend is
  available. Set `SDL3_TEST_GPU=1` to require the hardware path.

### GPU resources and transfers

- Hardware-independent checks cover selectors, size/range validation,
  mip extents and texture transfer byte counts.
- Hardware paths cover buffer and texture upload, copy and download,
  readback, invalid operations and escaped resource handles.

### GPU shaders and graphics pipelines

- A compiled standalone Chez probe exercised shader code size and
  vertex attribute footprint validation at the Uint32 limit.
- Integration checks include shader layout and entry point validation,
  vertex buffers, attributes, masks, and attachment state. Native and
  managed hardware tests create shaders and graphics pipelines from
  MSL on supported Metal devices, with an explicit skip elsewhere.

### GPU commands and presentation

- A compiled standalone Chez probe checked vertex draw footprints at
  the Uint32 limit, including overflow rejection.
- Runtime tests cover offscreen clear/readback, cancellation, fence
  status, nested/escaped scopes, optional resolve and depth passes,
  sampler and uniform bindings and indexed Metal triangle readback.
  Native tests exercise a vertex-buffer draw and a visible frame scope.

### GPU compute

- A compiled standalone Chez probe passed compute workgroup, dispatch
  and indirect range validation at Uint32 boundaries.
- Managed runtime tests cover pure validation, direct and indirect
  Metal dispatch, read-only buffer and uniform bindings, cancellation,
  nested and escaped scopes, and optional storage texture readback.
- The native fixture covers successive direct and indirect dispatches
  and verifies downloaded results.

### I/O streams and serialization

- A compiled Chez probe passed range/offset arithmetic at native
  integer boundaries and signed scalar conversion checks.
- Negative typechecking probes rejected read access to a write-only
  stream and write access to a read-only stream.
- Managed tests exercise fixed and dynamic memory streams, partial
  and exact transfers, seeking, EOF, signed and unsigned scalar
  layouts, allocation limits, escaped aliases and all six file modes.
- Native tests additionally include a test-only not-ready stream
  and a close callback returning failure.

### Filesystem

- An executed Chez probe with a standalone C callback fixture
  verified path validation, copied UTF-8 strings, accumulator
  updates, native and callback error propagation, successful early
  stopping, empty enumeration and active-scope cleanup.
  The probe validates the callback ABI and managed logic, not
  actual SDL directory enumeration.
- Managed and native integration fixtures exercise path information,
  recursive parent creation, nonrecursive removal, file copy and
  rename, enumeration and globbing. They avoid creating real user
  preference directories.

### Storage

- An independent negative typecheck rejected a write using
  `Storage StorageReadOnly`.
- A standalone Chez/C fixture (not SDL) exercised the managed storage
  API's unsigned size transport, readiness rejection, exact byte
  buffer transfers, copied callback entries, native early stop,
  callback errors, close failure, combined callback/close failure,
  shutdown guards and scope cleanup.
- User-storage creation and platform/cloud backend behavior require
  testing on the target platform. The automated fixture uses generic
  file storage and a title root override, avoiding personal data.

### Native callbacks

- The standalone mock SDL C fixture uses the real generated bridge
  helper source and passed concurrency, delayed-cookie, overflow,
  contention, registration limits, UTF-8 truncation, log restoration,
  audio notification and filter checks.
- A separate Chez executable using the generated FFI wrappers and
  mocked SDL successfully polled typed notices, enforced overflow,
  copied UTF-8 logs, applied a native filter and rejected an escaped
  closed queue.
- The same C fixture passed AddressSanitizer and UndefinedBehaviorSanitizer
  with leak detection disabled (LeakSanitizer is unavailable here).

### Threading and atomics

- Standalone pthread-backed native bridge fixture: invalid arguments,
  thread creation failure cleanup, cached joins, signed wraparound,
  concurrent CAS updates, semaphore signal/wait/timeout and TLS destructor
  isolation. Passed normally and under AddressSanitizer and
  UndefinedBehaviorSanitizer with leak detection disabled.
- Separate Chez executable using the generated FFI wrappers
  and pthread-backed mock SDL ran the actual ThreadingChecks module:
  joins, returned-failure cleanup, lock and guard lifetime checks,
  timeout handling, native worker contention, atomic pointer exchange
  and full-width TLS values passed.

### Asynchronous I/O

- Standalone deferred SDL mock fixture: out-of-order completion,
  failed submissions, source copies, backpressure, partial reads,
  worker failure and cancellation, cleanup retry, wait error,
  unobserved whole-file loads and queue-destroy fallback. Passed
  normally and with AddressSanitizer and UndefinedBehaviorSanitizer
  (leak detection disabled; the fixture tracks live allocations).
- Separate Chez executable linked with the generated wrappers
  and the deferred mock backend ran the actual AsyncIOChecks module.
  Passed scoped buffers, pure metadata, close invalidation, copied
  writes, bounded reads, callback failure, whole-file loading and
  automatic cleanup.

### Lifecycle and platform services

- Standalone platform bridge fixture: locale allocation, bounds and
  cleanup, power estimates, metadata selectors, clipboard errors
  and dialog flags. Passed normally and with AddressSanitizer and
  UndefinedBehaviorSanitizer (leak detection disabled).
- A separate Chez executable linked against mocked SDL and the
  generated wrappers ran the actual LifecycleChecks module.
  Bounded event dispatch, frame limits, nested-loop rejection,
  returned callback failures, cleanup and platform queries passed.
- Interactive clipboard, dialogs and URL opening are not automated;
  Android runtime behavior remains unverified.

### Camera and system services

- Standalone native bridge fixture: camera format list limits,
  no-frame and failed acquisition, immediate frame release even on
  failed duplication, transfer of the owned surface, environment
  snapshot bounds, argument-vector allocation and copy failures,
  process status and property cleanup, shared function slots, and
  bounded clipboard data copy. Passed normally and with
  AddressSanitizer and UndefinedBehaviorSanitizer (leak detection
  disabled, the fixture tracks live allocations).
- An isolated Chez executable linked to generated wrappers
  and mocked SDL ran the actual RemainingChecks module. Calendar
  round trips, environment mutation and escaped-handle checks,
  subprocess status, known CRC vector, random state and GUID
  handling, and non-capturing camera enumeration passed.
- Real camera capture, interactive clipboard and the actual shared-object
  fixture require SDL-linked execution on a supported host.

## Core safety and compatibility

- The actual ReleaseChecks module ran in an isolated Chez executable
  against a synthetic shim. Version and identity validation, stale error
  handling, invalid input rejection, oversized buffers, alias invalidation,
  nested subsystem reference release and shutdown protection passed.
  Unexpected native calls in that synthetic shim abort the process.
  This validates the Idris paths, not SDL's actual implementation.

## Bash development tooling

- Development and release scripts use Bash and standard Unix utilities.
  The ABI checker compiles a small C dynamic-loader probe.
- The regression suite accepted an exact synthetic native export set,
  rejected missing symbols, wrong fingerprints and incompatible SDL
  versions, tested ordinary and forced process-group deadlines, and
  checked discovery of all registered examples and the profile.
- A changed GPU selector reached both generated layers and changed the
  ABI fingerprint. Read-only verification rejected deliberately drifted
  generated files without modifying them.
- The native build configuration stamp was tested with a synthetic
  compiler and pkg-config fixture. A missing SDL development package
  produces an early diagnostic.
- The example checker was exercised with an Idris2 adapter because Pack
  was unavailable in the development environment.

## Native integration and platform verification

The development environment did not have the real SDL3 headers, libraries
or Pack needed to run the complete native-backed release checks. The
shell tooling was validated on Linux; macOS Bash 3.2 execution, clean Pack
installation, native dynamic-library loading, the complete real SDL
integration suite and the updated GitHub Actions jobs remain release
verification requirements.

Dummy backends and mock fixtures cannot establish real compositor and
fullscreen behavior, high-DPI handling, physical input, actual audio
timing or microphone capture, real GPU rendering and compute, platform
storage persistence or cloud behavior. Verify these on supported hosts
using the subsystem guides and release checklist. The validation record
does not imply that a final release has been published.
