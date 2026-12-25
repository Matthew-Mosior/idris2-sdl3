# Camera and portable system services

The managed API covers camera capture, realtime time/calendar conversions,
private environments, subprocess tracking, dynamic library loading, binary clipboard
reads, GUID utilities, bounded checksums and explicit-state pseudo-random
operations. All of these modules are reexported by `SDL3`.

SDL 3.4.0 or later within major version 3 is required. Coverage is
not exhaustive across all SDL headers and macros.

## Camera capture

`SDL3.Camera` exposes compiled drivers, active driver, device IDs, names,
physical position, bounded supported output format lists, scoped camera
opening, asynchronous permission state and negotiated output format.
Camera events use the event kinds and `CameraDeviceID` described in
[Events.md](Events.md).

```idris
-- Run only following an explicit request to use a camera.
capture : CameraDeviceID -> IO (Either SDLError (Maybe SurfaceInfo))
capture id = withSDL [Camera] $
  withCamera id Nothing $ \camera =>
    withCameraFrame camera $ \timestamp, surface => getSurfaceInfo surface
```

A successful camera open does not imply permission or the presence of a
frame. Poll `getCameraPermission` or observe the existing camera approved
and denied events. `withCameraFrame` is nonblocking and returns
`Right Nothing` if a frame is not ready. When a frame is ready, the native
bridge duplicates it and immediately releases the borrowed camera surface
with `SDL_ReleaseCameraFrame`, even if duplication fails. The copy is
an ordinary scoped `Surface` and may be read, converted or uploaded
using the prior graphics APIs. Do not retain it after the callback.

The copies cost memory and bandwidth, but avoid exposing a borrowed native
frame or allowing it to escape and starve the native queue. The managed
interface does not provide zero-copy frame access or video/audio encoding.
The native backend supplies timestamps. Device removal and permission
decisions remain asynchronous. Test fixtures do not open a real camera.

## Realtime clock and calendar

`SDL3.Time` distinguishes signed epoch nanoseconds (`WallTime`) from
monotonic timer values. It exposes:

- `getCurrentTime`, `timeToCalendar`, `calendarToTime`
- Local or UTC calendar decomposition, including nanoseconds and UTC
  offset in seconds east of UTC.
- `daysInMonth`, `calendarDayOfYear`, `calendarDayOfWeek`, and locale
  date/time display preferences.

Calendar calculations accept years 1–9999. Conversion to a native
timestamp checks the narrower signed 64-bit nanosecond range before
calling SDL. Invalid dates and leap seconds are rejected rather than
normalized. Pre-epoch fractional seconds are normalized to a whole
second and a positive nanosecond remainder before SDL conversion,
avoiding rounding inconsistencies on older SDL backends. The very
first partial second of the signed timestamp range cannot be passed
to the native API via this normalization and returns an explicit error.
SDL can reject additional extreme timestamps. Local time depends on
the host's timezone database, and this API does not resolve ambiguous
local times without an explicit UTC offset.

## Environment and process control

`SDL3.Environment` provides main-thread scoped private environments
created empty or copied from the C runtime environment. Empty values
are distinguished from missing keys. The API supports overwrite policy,
unset, and copied `name=value` listings. It does not mutate the global
C runtime environment. Do not concurrently change the C runtime
environment through foreign APIs while inheriting it.

`SDL3.Process` starts a program with an explicit argument vector and
optional private environment. No shell is implicitly invoked, arguments
are copied into a native NULL-terminated array, and argument vectors are
limited to 256 entries and one MiB of UTF-8 data. Operating systems can
impose stricter limits. Use a trusted executable and arguments.

```idris
result <- withProcess "/usr/bin/true" [] Nothing waitProcess
```

The process handle owns SDL's tracking object, not the lifetime of the
child OS process. On either returned result it destroys the tracking
object. **It does not implicitly terminate or wait for the child.**
Call `pollProcess`, `waitProcess`, or `stopProcess` explicitly as
appropriate. Exit codes are signed and distinguishable from SDL
failures, including nonzero exit status and signals. Destroying a
tracking object invalidates all managed aliases. Blocking waits cannot
have a finite-time guarantee for arbitrary child programs.

Standard input is closed and output/error are inherited. Pipe-based
I/O, arbitrary process property configuration, working directories,
and background process policies remain deferred. In particular a
blocking wait on a future pipe-enabled process must be coordinated with
draining its output.

## Shared objects

`SDL3.SharedObject` provides scoped `withSharedObject` and
`withSharedFunction`. Load only trusted native code. The latter
resolves an exported C function into an owned native slot whose first
member has type `SDL_FunctionPointer`. The slot and library are
released in that order and any escaped managed aliases are invalid.

`unsafeWithSharedFunctionSlot` lets a native C adapter inspect the slot
and invoke a function with a signature and calling convention it already
knows. It must not retain the function or slot. No conversion between
function pointers and data pointers is performed. There is intentionally
no generic runtime invocation of arbitrary signatures from Idris.

## Binary clipboard

`SDL3.Clipboard` supplements the [text clipboard API](Lifecycle.md) with MIME
enumeration, type presence checking, explicit clearing and
`withClipboardData`. Binary data is copied into an exact-sized
`ByteBuffer n` within a callback, preserving embedded zero bytes.
A caller-chosen byte limit is enforced after SDL retrieves its native
allocation, so it bounds the Idris-side copy rather than the native
allocation. All calls require the main thread and initialized Video.
The test suite does not read or change the user's clipboard.
Retained MIME providers and MIME-writing callbacks need a separate
native callback ownership protocol.

## GUID, checksums and random utilities

- `SDL3.GUID` validates exactly 32 ASCII hexadecimal digits and
  normalizes them through SDL's native GUID functions. Joystick GUID
  metadata distinguishes absent fields from available vendor, product,
  version and CRC values. The existing joystick string API is unchanged.
- `SDL3.Checksum` exposes CRC-16, CRC-32 and MurmurHash3 over checked
  `ByteBuffer n` ranges. CRC seeds can be chained across chunks,
  whereas MurmurHash3 seeds cannot be used for incremental hashing.
- `SDL3.Random` exposes explicit independent 64-bit state,
  32 pseudo-random bits, and bounded pseudo-random integers. Each call
  returns the successor state and result together. There is no shared
  global generator, and the supplied state is not modified.
  Neither these random operations nor the checksums are cryptographic.

## Coverage limitations

| Area | Unsupported or partially covered |
| --- | --- |
| SDL dialogs and tray | Async file dialogs, tray menus and retained callbacks |
| Native graphics interop | OpenGL, Vulkan, Metal, EGL native contexts and handles |
| Camera | Zero-copy frames, real hardware/permission behavior and backend properties |
| Process and environment | Pipe I/O, arbitrary process properties, global process-environment mutation |
| Clipboard | Retained MIME providers, custom data writes |
| Time | Windows FILETIME conversion and extreme native timestamp behavior |
| Core utilities | Remaining rectangle, string, math, assert, sorting and allocator APIs |
| Existing subsystems | Remaining advanced GPU, audio, input, render and surface operations listed in the [subsystem documentation](APICoverage.md) |
| Native host/runtime integration | Custom I/O or storage vtables, mobile entry points, callbacks into arbitrary Idris closures |

## Validation

```sh
make verify
make -C support test-remaining
pack run sdl3-remaining-example
cd test
pack cleanbuild && pack run
```

The standalone fixture exercises native camera acquisition/release and
failure paths, environment lists, argument vector ownership, process
status and native symbol slots, and binary clipboard copy boundaries.
The native integration suite builds a local shared-object fixture and
tests the actual native call with an explicitly known C signature.
The Idris integration suite verifies calendar round trips, private
environment behavior, subprocess exit status (POSIX), utilities,
scope invalidation and non-capturing camera enumeration. Real camera
capture and interactive clipboard tests require explicit application
actions and are not automated.
