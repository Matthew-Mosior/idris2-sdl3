# Idris2 bindings to SDL3

This library provides Idris2 bindings to
[SDL3](https://github.com/libsdl-org/SDL) for graphics, audio, input,
application development and native system services.

It exposes SDL through a typed Idris2 API and a low-level foreign function
interface (FFI). Dependent types describe buffer sizes, access permissions,
shader stages and callback sources. Scoped resource management tracks
native handle lifetimes, while a C shim adapts SDL's native types and
calling conventions to the Idris2 runtime.

The minimum supported SDL version is 3.4.0.

## Contents

- [Building](#building)
- [Features](#features)
- [Architecture](#architecture)
- [C shim](#c-shim)
- [Resource management](#resource-management)
- [API](#api)
- [Getting started](#getting-started)
- [Graphics](#graphics)
- [Events, devices and audio](#events-devices-and-audio)
- [I/O and storage](#io-and-storage)
- [Callbacks and concurrency](#callbacks-and-concurrency)
- [Application lifecycle and platform services](#application-lifecycle-and-platform-services)
- [Examples](#examples)
- [Testing and profiling](#testing-and-profiling)
- [Compatibility and limitations](#compatibility-and-limitations)
- [License](#license)

## Building

Requirements:

- Idris2 (Chez Scheme backend) and [pack](https://github.com/stefan-hoeck/idris2-pack)
- SDL 3.4.0 or later within major version 3, including development headers
- [ref1](https://github.com/stefan-hoeck/idris2-ref1), resolved by Pack
- A C11 compiler, make and pkg-config
- Bash 3.2+ and standard Unix tools (including SHA-256 and nm) for
  binding generation and verification
- GNU coreutils (`timeout` or `gtimeout`) for bounded test execution

On macOS, SDL can be installed using Homebrew:

```sh
brew install sdl3 pkg-config coreutils
export PKG_CONFIG_PATH="$(brew --prefix sdl3)/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
```

On Linux, install SDL3 from your distribution if it provides version 3.4
or newer, or build SDL from the upstream release sources.

From the repository root:

```sh
pack build
```

Alternatively:

```sh
make build
```

To use the library in an Idris2 package, add `sdl3` to its dependencies
in the `.ipkg` file and make the package available to Pack. The
repository's [pack.toml](pack.toml) provides a local package configuration.

### Native library installation

The `sdl3.ipkg` preinstall hook runs `make -C support install`.
The native Makefile discovers SDL using pkg-config and builds
`libsdl3-idris.dylib` on macOS or `libsdl3-idris.so` on Linux.

```mermaid
flowchart TD
    A["Pack builds or installs sdl3"] --> B["sdl3.ipkg preinstall hook"]
    B --> C["support/Makefile"]
    P["SDL headers and libraries via pkg-config"] --> C
    C --> D["libsdl3-idris.so or .dylib"]
    D --> E["Package-local lib/"]
    E --> F["Installed Idris2 package"]
    F --> G["Chez executable application bundle"]
    H["System SDL3 shared library"] --> G
```

Pack may request permission to execute the native build hook. Normally
the shim is copied into the Chez application bundle during code
generation. SDL's own shared library must also be visible to the
operating system's dynamic loader.

After updating the bindings or SDL headers, reinstall the package and
rebuild applications that depend on it:

```sh
pack remove sdl3
pack install sdl3
```

The helpers `scripts/with-native.sh` and `scripts/copy-native.sh` are
available for manual library discovery and application-bundle staging
when necessary.

## Features

| Area | Functionality |
| --- | --- |
| Foundation | Initialization, versions, timers, errors, logging, hints and metadata |
| Resource management | Scoped handles, alias invalidation, subsystem reference management and indexed native memory |
| Video | Drivers, displays, display modes, windows, high-DPI coordinates and fullscreen configuration |
| 2D graphics | Renderers, textures, render targets, geometry, drawing and pixel readback |
| CPU graphics | Surfaces, palettes, pixel formats, colorspaces, blitting and pixel conversion |
| GPU | Devices, swapchains, buffers, textures, samplers, transfers, shaders, graphics and compute pipelines |
| Events and input | Typed event snapshots, bounded queues, user events, keyboard, mouse and text input |
| Devices | Joysticks, gamepads, virtual controllers, touch, pen, haptic devices and sensors |
| Audio | Playback and recording devices, stream conversion, queued PCM and WAV loading |
| I/O | Access-indexed file and memory streams, bounded transfers and endian-aware serialization |
| Filesystem | Application and user paths, metadata, directory operations, enumeration and globbing |
| Storage | Read-only title storage, writable user storage and generic file-backed containers |
| Async I/O | Bounded completion queues, offset transfers, copied writes, scoped outcomes and ordered close |
| Callbacks | Retained native event watches, log capture, audio notifications and declarative event filters |
| Concurrency | Native workers, TLS, mutexes, read/write locks, semaphores, condition variables, spinlocks and atomics |
| Lifecycle | Managed desktop application loop, event dispatch and lifecycle notifications |
| Platform | CPU and power information, locales, clipboard, URL opening, simple dialogs and guarded Android queries |
| System utilities | Camera capture, calendar time, environments, subprocesses, shared objects, GUIDs, checksums and random utilities |

The managed interfaces combine static type constraints with runtime checks
for native state, capacity, ownership and platform capabilities. The
library does not attempt to reimplement SDL in Idris2.

## Architecture

```mermaid
flowchart TD
    A["Idris2 application"] --> S["SDL3 umbrella module"]
    subgraph Managed["Managed Idris2 API"]
        S --> V["Video / Render / Surface / GPU"]
        S --> I["Events / Input / Devices / Audio"]
        S --> O["IOStream / Storage / Filesystem / AsyncIO"]
        S --> P["Callbacks / Threading / Lifecycle / Platform"]
        S --> F["Foundation / System utilities"]
        V --> R["Internal resource and validation helpers"]
        I --> R
        O --> R
        P --> R
        F --> R
    end
    V --> B["SDL3.Raw"]
    I --> B
    O --> B
    P --> B
    F --> B
    R --> B
    B --> C["sdl3-idris C shim"]
    C --> D["SDL3 native library"]
    D --> E["OS services / Drivers / Hardware"]
```

The library consists of three principal layers:

| Layer | Responsibility |
| --- | --- |
| Managed Idris2 API | Typed configuration and results, scope management, checked transfers and user-facing operations |
| `SDL3.Raw` | Low-level `%foreign` declarations, primitive operations and generated selectors |
| Native C shim | SDL ABI adaptation, native allocation, structure conversion and callback/worker integration |

The umbrella module [SDL3](src/SDL3.idr) reexports the managed interfaces.
Individual modules can be imported when a narrower set of names is
preferred. The `SDL3.Internal.*` modules implement common checks and
resource mechanisms and are not intended as application-facing APIs.

The library uses ref1 for its real-world linear timer primitive
(`ticksNS1 : F1 World Bits64`). SDL operations with observable side
effects run in `IO`, rather than exposing a polymorphic state token
for arbitrary native operations.

## C shim

The C shim in [support/sdl3-idris.c](support/sdl3-idris.c), with its
corresponding [header](support/sdl3-idris.h), isolates Idris2 code from
SDL's C representation and platform-dependent implementation details.

Its responsibilities include:

- Normalizing native integer widths, flags, booleans and return values.
- Resolving native constants against the SDL headers rather than
  embedding their numeric values in the managed API.
- Translating C structures and unions using native accessors and
  copied snapshots, including events, display modes and device data.
- Adapting variadic interfaces, such as error reporting and logging,
  to non-variadic FFI calls.
- Checking native sizes, ranges, pitches and allocation results before
  passing arguments to SDL.
- Copying strings, lists and temporary native data into owned storage.
- Allocating and destroying native resources using the matching SDL
  allocation and release functions.
- Managing native callback registrations, bounded queues, worker
  tasks and asynchronous transfer storage.
- Reporting the shim identity and compiled and linked SDL versions.

### Foreign calls

```mermaid
sequenceDiagram
    participant A as Application
    participant I as Managed Idris2 API
    participant R as SDL3.Raw
    participant C as C shim
    participant S as SDL3

    A->>I: Call managed operation
    I->>I: Validate input and resource liveness
    I->>R: Invoke primitive
    R->>C: Fixed-width FFI arguments
    C->>C: Validate native representation
    C->>S: Native operation
    S-->>C: Result or native failure
    C-->>R: Normalized result or owned snapshot
    R-->>I: Foreign result
    I->>I: Decode result and release temporary data
    I-->>A: Return typed value or SDLError
```

Fallible managed operations generally return `IO (Either SDLError a)`.
The error records the operation and its diagnostic message. Checked
operations clear stale diagnostics before execution and capture SDL's
thread-local error promptly on failure. A fallback message is supplied
if SDL reports failure without setting a diagnostic.

Copied results do not depend on the lifetime of temporary native
structures. Optional values, native fallback values and partial I/O
results retain the semantics documented by their respective APIs.

### Binding generation

[scripts/generate-bindings.sh](scripts/generate-bindings.sh) reads
the hand-maintained [binding manifest](scripts/bindings/wrappers.def),
[selector tables and templates](scripts/bindings/README.md). It also
assembles the C bridge sources in `scripts/`. It is not a
general-purpose C header parser.

```mermaid
flowchart TD
    T["Audited wrapper and selector tables"] --> G["generate-bindings.sh"]
    U["C and Idris2 templates"] --> G
    C["Native bridge implementations"] --> G
    M["release.json"] --> G
    G --> R["src/SDL3/Raw.idr"]
    G --> H["support/sdl3-idris.h"]
    G --> S["support/sdl3-idris.c"]
    G --> K["Event kind and GPU format selectors"]
    R --> V["check-source.sh"]
    H --> V
    S --> V
    K --> V
    A["Core API inventory and package metadata"] --> V
```

Generated sources are committed to the repository. Regeneration is
not required for an ordinary package build.

```sh
bash scripts/generate-bindings.sh
make verify
```

Verification regenerates into a temporary directory without changing
tracked sources. It checks reproducibility, paired FFI declarations,
module metadata and the managed API inventory. The generator uses a
length-prefixed SHA-256 input to compute the 64-bit shim fingerprint. The native
ABI check uses `nm` and a small C probe that opens the exact shared
library and calls its version and fingerprint functions.

The generated 64-bit shim fingerprint is shared by the Idris2 bindings
and the native library. `prepareMain` and `withSDL` check this identity
and SDL's header/runtime compatibility before initialization.

## Resource management

The managed API uses scoped ownership instead of exposing ordinary
native destruction functions directly. An internal resource slot
holds either a live native handle or `Nothing`. Copies of a managed
handle share that slot.

```mermaid
stateDiagram-v2
    [*] --> Live: Acquisition succeeds
    Live --> Live: Checked use
    Live --> Closed: Invalidate slot then release native handle
    Closed --> Closed: Reject subsequent native access
```

A typical `with...` operation follows this contract:

- Acquire the native resource and track its active scope.
- Run an Idris2 action with the managed handle.
- Invalidate its aliases before releasing the native resource.
- Return the action's result, including explicitly returned errors.

If acquisition fails, the action is not run. Resources that depend
on another resource should be nested inside that resource's scope.
An escaped alias remains an Idris2 value, but subsequent checked
access to its closed native resource fails.

For example, a window retains its video-subsystem reference until
the window is destroyed. A renderer is scoped within its window
and a texture within its renderer:

```mermaid
sequenceDiagram
    participant A as Application
    participant V as Video subsystem
    participant W as Window
    participant R as Renderer
    participant T as Texture

    A->>V: Acquire subsystem reference
    A->>W: Create window
    A->>R: Create renderer for window
    A->>T: Create texture for renderer
    A->>R: Draw using texture
    A->>T: Invalidate and destroy
    A->>R: Invalidate and destroy
    A->>W: Invalidate and destroy
    A->>V: Release subsystem reference
```

Repeated subsystem requests within a scope are combined into a mask.
Separate nested scopes retain their own SDL subsystem references.
Global `shutdown` is rejected while tracked scopes remain active.

### Dependent types

Selected invariants are expressed directly in Idris2 types:

| Type | Invariant |
| --- | --- |
| `ByteBuffer n` | Logical native byte capacity is indexed by its size |
| `Fin n` | Individual byte accesses stay within the buffer index |
| `IOStream access` | Reads and writes require corresponding access evidence |
| `Storage access` | Read-only title storage cannot be passed to writable operations |
| `AsyncFile access` | Read/write submissions use the corresponding file mode |
| `GPUBuffer n` | GPU buffer capacity is retained at the type level |
| `GPUTransferBuffer direction n` | Transfer direction and byte capacity are indexed |
| `GPUShader stage` | Vertex and fragment shaders have distinct stages |
| `CallbackQueue source` | Notices correspond to the registered callback source |

For example, the byte-buffer API exposes:

```idris
withBytes : (n : Nat) ->
            (ByteBuffer n -> IO (Either SDLError a)) ->
            IO (Either SDLError a)

readByte : ByteBuffer n -> Fin n -> IO (Either SDLError Bits8)

writeByte : ByteBuffer n -> Fin n -> Bits8 -> IO (Either SDLError ())
```

The type-level index constrains byte access, while actual allocation
and resource liveness are checked at runtime. This is not a static
proof that all native operations succeed or that handles are unique.

Managed resources are generally main-thread-confined. Cleanup is
guaranteed for normally returned successes and failures, not arbitrary
runtime exceptions, forced cancellation or abrupt process termination.
Return a `Left SDLError` from inside a resource scope rather than
terminating the process there.

See [Resource management](docs/ResourceManagement.md) for the detailed
ownership rules and exceptions for individual resource families.

## API

### Foundation

| Module | Functionality |
| --- | --- |
| `SDL3.App` | Entry-point preparation, thread checks and application metadata |
| `SDL3.Init` | Scoped subsystem initialization and shutdown |
| `SDL3.Error` | Structured errors, error snapshots and checked operations |
| `SDL3.Version` | SDL versions, revision and native ABI identity |
| `SDL3.Log` | Non-variadic logging and log priorities |
| `SDL3.Hints` | Hints and priority-based configuration |
| `SDL3.Properties` | Scoped property groups and typed property values |
| `SDL3.Timer` | Timers, delays and performance counters |
| `SDL3.Memory` | Scoped zeroed native buffers with indexed access |

### Graphics

| Module | Functionality |
| --- | --- |
| `SDL3.Video` | Drivers, screen saver and system appearance |
| `SDL3.Video.Types` | Window/display identifiers, geometry and native selectors |
| `SDL3.Display` | Displays, bounds, orientation and display modes |
| `SDL3.Window` | Scoped windows and desktop window configuration |
| `SDL3.Pixels` | Pixel formats, colorspaces and buffer conversion |
| `SDL3.Surface` | CPU surfaces, palettes, BMP I/O, blitting and pixel access |
| `SDL3.Render` | Renderers, textures, drawing, geometry, uploads and readback |
| `SDL3.Render.Types` | Render coordinates, colors and renderer/texture configuration |
| `SDL3.GPU` | Devices, capabilities and scoped window claims |
| `SDL3.GPU.Types` | GPU configuration and presentation selectors |
| `SDL3.GPU.Formats` | Generated SDL texture format selectors |
| `SDL3.GPU.Resources` | GPU buffers, textures, samplers and transfers |
| `SDL3.GPU.Pipeline` | Stage-indexed shaders and graphics pipelines |
| `SDL3.GPU.Commands` | Command buffers, fences, render passes and presentation |
| `SDL3.GPU.Compute` | Compute pipelines, storage bindings and dispatch |

### Events, input and multimedia

| Module | Functionality |
| --- | --- |
| `SDL3.Events` | Polling, waiting, queues, user events and dispatch |
| `SDL3.Events.Kinds` | Generated event kind selectors |
| `SDL3.Events.Types` | Typed event snapshots and payloads |
| `SDL3.Input` | Keyboard, mouse and window text input |
| `SDL3.Device.Types` | Shared input device identifiers and selectors |
| `SDL3.Joystick` | Joystick discovery, controls and feedback |
| `SDL3.Gamepad` | Gamepad discovery, mappings, controls and sensors |
| `SDL3.VirtualJoystick` | Virtual joysticks and gamepads |
| `SDL3.Touch` | Touch devices and active finger snapshots |
| `SDL3.Pen` | Pen device type, axes and synthetic input helpers |
| `SDL3.Haptic` | Haptic devices and force-feedback effects |
| `SDL3.Sensor` | Sensors and length-indexed samples |
| `SDL3.Audio` | Audio devices, streams, PCM conversion and WAV loading |
| `SDL3.Camera` | Camera discovery, permissions and copied capture surfaces |

### I/O and storage

| Module | Functionality |
| --- | --- |
| `SDL3.IOStream` | Access-indexed file and memory streams |
| `SDL3.Serialization` | Integer serialization in explicit byte orders |
| `SDL3.Filesystem` | Path discovery, mutations, enumeration and globbing |
| `SDL3.Filesystem.Types` | Path metadata, enumeration and glob selectors |
| `SDL3.Storage` | Access-indexed title, user and generic file storage |
| `SDL3.AsyncIO` | Asynchronous file operations and completion queues |

### Concurrency and system services

| Module | Functionality |
| --- | --- |
| `SDL3.Callbacks` | Retained native registrations and deferred notices |
| `SDL3.Threading` | Native workers, synchronization, TLS and atomics |
| `SDL3.Lifecycle` | Managed application runner and lifecycle events |
| `SDL3.Platform` | Platform, locales, CPU, power, text clipboard and Android queries |
| `SDL3.Time` | Wall-clock time, calendars and date/time preferences |
| `SDL3.Environment` | Scoped environment snapshots and mutation |
| `SDL3.Process` | Scoped subprocess creation and status |
| `SDL3.SharedObject` | Shared library and native symbol scopes |
| `SDL3.Clipboard` | Bounded binary clipboard reads |
| `SDL3.GUID` | GUID conversion between byte and string representations |
| `SDL3.Checksum` | Native buffer checksum and hashing utilities |
| `SDL3.Random` | Explicit-state pseudo-random number generation |
| `SDL3.Raw` | Unsafe low-level native FFI and primitive operations |

The module source contains the individual function signatures and
documentation. [CoreAPI.txt](docs/CoreAPI.txt) inventories the managed
public declarations, and [API coverage](docs/APICoverage.md) identifies
the implemented and deferred native functionality.

## Getting started

The following program initializes SDL's event subsystem and reads the
nanosecond timer. It needs no display or audio device.

```idris
module Main

import SDL3
import System

%default covering

main : IO ()
main = do
  Right () <- prepareMain | Left err => die (show err)
  result <- withSDL [Events] $ do
    start <- ticksNS
    delay 10
    stop <- ticksNS
    printLn (stop - start)
    pure (Right ())
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (_, Left err) => die (show err)
    (Right (), Right ()) => pure ()
```

Call `prepareMain` on the process's initial thread before using managed
SDL resources. It prepares SDL for Idris2's desktop entry point. It
does not install SDL's native application callback machinery.

## Graphics

SDL provides a high-level 2D renderer (hardware or software) and an
explicit GPU interface, along with CPU-side surfaces for pixel operations.

```mermaid
flowchart TD
    W["Window"] --> R["SDL renderer"]
    R --> T["Textures"]
    R --> D["2D draw calls"]
    T --> D
    D --> P["Render present"]
    W --> C["GPU window claim"]
    G["GPU device"] --> C
    G --> B["Buffers / Textures / Samplers"]
    G --> L["Graphics / Compute pipelines"]
    G --> Q["Command buffer"]
    C --> F["Borrowed swapchain image"]
    F --> RP["Render pass"]
    Q --> RP
    Q --> CP["Compute pass"]
    B --> RP
    B --> CP
    L --> RP
    L --> CP
    RP --> S["End pass, submit and wait"]
    CP --> S
    S --> X["Presentation or readback as applicable"]
    U["CPU surface"] --> T
```

The renderer and GPU routes represent alternative ways to draw to a
window, not a requirement to use both simultaneously.

### Windows, surfaces and rendering

Use `withWindow` to acquire a window and `withRenderer` for a
renderer associated with that window. Window sizes distinguish
logical coordinates from physical pixel dimensions.

CPU surfaces can be manipulated without a renderer, converted to
other pixel formats, blitted, or uploaded into textures. Palettes and
surfaces have independent ownership rules. Readback returns a scoped
CPU surface rather than a borrowed native pixel pointer.

A minimal renderer action clears a window using a solid color:

```idris
drawWindow : Window -> IO (Either SDLError ())
drawWindow window = withRenderer window Automatic $ \renderer => do
  Right () <- setRenderDrawColor renderer (MkColor 20 30 48 255)
    | Left err => pure (Left err)
  Right () <- renderClear renderer | Left err => pure (Left err)
  renderPresent renderer
```

Pass this action to `withWindow` after preparing the main thread.
For a responsive application, render inside an event loop.

See [Video](docs/Video.md), [Rendering](docs/Rendering.md) and
[Surfaces](docs/Surfaces.md).

### GPU devices, resources and pipelines

The GPU API exposes explicit resource creation, graphics and compute
pipeline configuration, command recording, render/compute passes and
synchronous transfer helpers. Shader formats and feature support are
queried from the device. Applications provide shader code and matching
resource layouts, not Idris2-generated shaders.

```mermaid
flowchart TD
    A["Create device and prepare resources"] --> B["Build pipeline"]
    B --> C["Acquire command buffer"]
    C --> D{"Recording kind"}
    D -->|Render| E["Begin render pass"]
    D -->|Compute| F["Begin compute pass"]
    E --> G["Bind pipeline and issue draws"]
    F --> H["Bind pipeline and dispatch workgroups"]
    G --> I["End pass"]
    H --> I
    I --> J["Submit command and wait"]
    J --> K["Present or read back as applicable"]
```

A borrowed swapchain image belongs to the command that acquired it.
Returning a recording error after successful drawable acquisition
does not roll back the frame: SDL requires submission in this case.
The managed command scope waits before returning to enclosing
resource scopes.

See [GPU devices](docs/GPU.md), [GPU resources](docs/GPUResources.md),
[Graphics pipelines](docs/GPUPipeline.md),
[GPU commands](docs/GPUCommands.md) and [GPU compute](docs/GPUCompute.md).

## Events, devices and audio

Native SDL event unions are decoded into independent typed event
snapshots. Applications can poll or wait for events, bound the
number of events dispatched per iteration, register user events,
and query keyboard, mouse and controller state.

Joystick, gamepad, haptic and sensor scopes retain the relevant
subsystem references. Virtual controllers allow input injection
without physical controller hardware.

Audio devices and streams support playback, recording and SDL-managed
PCM format conversion. A stream can also be used for conversion
without opening a physical playback or recording device.

```mermaid
flowchart LR
    W["WAV / Application PCM"] --> S["Audio stream"]
    S --> C["Format / Channel / Rate conversion"]
    C --> P["Playback device"]
    R["Recording device"] --> T["Audio stream"]
    T --> I["Application PCM buffer"]
```

See [Events](docs/Events.md), [Input devices](docs/Devices.md)
and [Audio](docs/Audio.md).

## I/O and storage

The library provides separate interfaces for synchronous streams,
filesystem operations, abstract storage containers and asynchronous
file transfers.

```mermaid
flowchart TD
    A["Application data"] --> I["IOStream"]
    A --> S["Storage"]
    A --> F["Filesystem"]
    A --> Q["AsyncIO"]
    I --> B["Files / Fixed memory / Growable memory"]
    S --> T["Title storage - read only"]
    S --> U["User / Generic file storage - read and write"]
    F --> P["Paths / Metadata / Directory operations"]
    Q --> C["Explicit-offset native file requests"]
```

Synchronous streams support bounded transfers, exact integer
serialization, seeking, status queries and file loading. The access
index prevents an operation that requires write access from receiving
a read-only stream. Storage containers add readiness, space and
whole-file operations for persistent application data.

For example, serialize one 16-bit big-endian integer into a growable
memory stream and read it back:

```idris
roundTrip : IO (Either SDLError Bits16)
roundTrip = withDynamicIOStream $ \stream => do
  Right () <- writeU16IO IOBigEndian stream 42
    | Left err => pure (Left err)
  Right _ <- seekIO stream IOSeekStart 0
    | Left err => pure (Left err)
  readU16IO IOBigEndian stream
```

See [I/O streams](docs/IOStreams.md), [Filesystem](docs/Filesystem.md)
and [Storage](docs/Storage.md).

## Callbacks and concurrency

### Retained callbacks

SDL can invoke native callbacks from threads other than the Idris2
application thread. The callback bridge avoids retaining managed
Idris2 closures across this boundary.

```mermaid
flowchart LR
    subgraph N["SDL-owned producer thread"]
        A["Event / Log / Audio notification"] --> B["Native C trampoline"]
        B --> C["Copy notice into bounded FIFO"]
    end
    subgraph M["Idris2 main thread"]
        C --> D["Poll / Drain / Dispatch"]
        D --> E["Typed CallbackNotice"]
        E --> F["Idris handler"]
    end
```

The bridge uses preallocated queues and registration cookies. It
does not block waiting for queue space or invoke managed code on the
producer thread. Queue statistics expose dropped notifications.
Closing a scope detaches and unregisters the callback before freeing
its queue. Late callbacks cannot resolve a retired cookie.

The event-watch queue observes events without consuming the
application's normal SDL event queue. Synchronous event filters
use declarative native policies instead of arbitrary Idris callbacks.

See [Callbacks](docs/Callbacks.md).

### Native threads and synchronization

The threading API exposes scoped joinable native workers, numeric
thread-local storage, synchronization primitives and atomic cells.
Workers may borrow supported native resources within a scoped join.

Managed handles remain main-thread-confined. Use runtime-supported
Idris concurrency for arbitrary Idris actions rather than passing
Idris closures to native SDL worker entry points.

See [Threading](docs/Threading.md).

### Asynchronous I/O

The asynchronous file API uses SDL's native background execution.
Submission and completion are distinct operations. The queue limits
outstanding work and reserved transfer memory, and write data is
copied before submission.

```mermaid
sequenceDiagram
    participant A as Idris2 application
    participant Q as Managed async queue
    participant S as SDL native I/O

    A->>Q: Submit checked offset read or write
    Q->>Q: Reserve slot and buffer budget
    Q->>S: Queue native request
    Q-->>A: Request ID
    S->>S: Perform background transfer
    S-->>Q: Native task outcome
    A->>Q: Poll or timed wait
    Q-->>A: Scoped completion
    A->>Q: Copy read bytes and return
    Q->>Q: Release completion and reserved capacity
```

A request ID indicates successful submission, not successful
completion. Closing a queue resolves outstanding work and associated
native resources according to the scope contract. No background
worker enters the Idris2 runtime.

See [Asynchronous I/O](docs/AsyncIO.md) for completion status,
timeouts, byte budgets and close ordering.

## Application lifecycle and platform services

The managed desktop runner, `runApplication`, requests the
appropriate subsystem references and drives initialization, bounded
event dispatch, frame iterations and cleanup.

```mermaid
flowchart TD
    A["prepareMain"] --> B["runApplication"]
    B --> C["Acquire subsystem references"]
    C --> D["Initialize application state"]
    D -->|Success| E["Dispatch bounded events"]
    D -->|Failure| R["Release subsystem references"]
    E -->|Continue| F["Run frame iteration"]
    F -->|Continue| E
    E -->|Stop or error| G["Application cleanup"]
    F -->|Stop or error| G
    G --> R
    R --> H["Return result"]
```

The diagram shows the normal loop, a configured frame limit may stop
the runner without another iteration. Cleanup receives the latest
successful application state and exit reason.

Platform services include locale and CPU discovery, power status,
clipboard access, application metadata, URL opening and simple
message boxes. The camera interface provides permission-aware
capture and scoped copies of captured frames. Other system
interfaces provide calendar conversions, isolated environments,
subprocess and shared-object scopes, GUIDs, checksums and explicit
random state. The checksum and pseudo-random operations are not
cryptographic primitives.

See [Lifecycle and platform services](docs/Lifecycle.md) and
[System utilities](docs/RemainingAPI.md).

## Examples

Runnable examples are registered in [pack.toml](pack.toml). From the
repository root, invoke `pack run` with the package name:

| Package | Demonstration |
| --- | --- |
| [sdl3-window-example](examples/window) | Window creation and size reporting |
| [sdl3-render-example](examples/render) | Drawing into a render target |
| [sdl3-surface-example](examples/surface) | CPU surface and pixel operations |
| [sdl3-events-example](examples/events) | Interactive event-driven rendering |
| [sdl3-devices-example](examples/devices) | Discovery and virtual gamepad input |
| [sdl3-audio-example](examples/audio) | WAV playback |
| [sdl3-gpu-example](examples/gpu) | GPU capabilities and Metal triangle |
| [sdl3-compute-example](examples/compute) | Metal compute and readback |
| [sdl3-iostream-example](examples/iostream) | Memory-stream serialization |
| [sdl3-filesystem-example](examples/filesystem) | Paths and directory entries |
| [sdl3-storage-example](examples/storage) | Title and persistent user storage |
| [sdl3-callbacks-example](examples/callbacks) | Native event notices |
| [sdl3-threading-example](examples/threading) | Atomic updates and semaphore signaling |
| [sdl3-asyncio-example](examples/asyncio) | Background write, close and read |
| [sdl3-lifecycle-example](examples/lifecycle) | Bounded application runner |
| [sdl3-remaining-example](examples/remaining) | Portable system utilities |

For example:

```sh
pack run sdl3-events-example
pack run sdl3-audio-example /absolute/path/to/file.wav
pack run sdl3-iostream-example
pack run sdl3-filesystem-example src/SDL3
```

In the event example, move the mouse to reposition the square and
press Escape or close the window to exit.

The default storage example only reads application content. To
explicitly write and reopen a small persistent example save:

```sh
pack run sdl3-storage-example --write-example-save
```

The Metal graphics and compute fixtures require an appropriate
backend and shader format.

## Testing and profiling

The test suite exercises the native C shim, the managed Idris2 API
and resource lifetimes. Standalone callback, threading, asynchronous
I/O, platform and system-service bridge fixtures can run without an
SDL installation.

```sh
make test
```

To build and run the Idris2 integration suite directly:

```sh
cd test
pack cleanbuild && pack run
```

From the repository root:

| Target | Purpose |
| --- | --- |
| `make verify` | Read-only source, generated binding and Core API verification |
| `make check-mocks` | Standalone native bridge tests with strict compiler warnings |
| `make check-sanitizers` | Bridge testing under ASan and UBSan, without leak detection |
| `make check-tools` | Regression tests for ABI checks, deadlines, example discovery and read-only verification |
| `make native-check` | Native symbol, shim identity and SDL version verification |
| `make test` | Bounded native and Idris2 integration tests |
| `make check-examples` | Typecheck all registered examples and the profiling package |
| `make release-check` | Execute all release verification targets in order |
| `make profile` | Run the profiling application |

The profiling application measures elapsed time for 100,000 calls to
`ticksNS` and accumulates a checksum to consume the results.

Headless CI uses SDL's dummy video and audio drivers where appropriate.
The integration and verification commands use GNU coreutils timeout
with a forced-kill grace period. On macOS, Homebrew coreutils provides
`gtimeout`. Hardware-dependent tests can skip when suitable devices are not
available. To require desktop GPU validation, run:

```sh
SDL3_TEST_GPU=1 make test
```

Shader-dependent GPU fixtures use MSL and may still be skipped on
backends that do not support it. The release checks do not replace
testing on actual desktop hardware or profiling application-specific
workloads.

See [Validation](docs/Validation.md) for recorded validation results.

## Compatibility and limitations

- SDL 3.4.0 or later within major version 3 is required. The linked
  SDL runtime must be at least as new as the build headers, including
  the patch version. SDL 3.6 or newer enables full device-form-factor
  discovery.
- The matching native shim must be available at runtime. A missing
  symbol may fail in the dynamic loader before the fingerprint check.
- The development and CI targets are Linux and macOS with the Chez
  Scheme backend. Native mobile startup, immediate mobile lifecycle
  hooks and other platforms are not fully validated.
- The managed API offers runtime-checked lifetimes with selected
  dependent-type invariants, not a complete linear ownership proof.
  Native operations, platform capabilities and allocations may fail.
- SDL's error state is thread-local, and managed error capture
  assumes execution on the originating native thread.
- Explicit unsafe interoperability functions and `SDL3.Raw` can
  bypass ownership, access and range checks. Do not destroy live
  managed resources or shut down SDL through raw calls.
- The library does not bind every SDL function or every specialized
  platform integration. See the coverage document for details.

The Core release candidate defines the intended managed source API.
Its declaration inventory is not a semantic compatibility proof.
Raw, internal and explicitly unsafe APIs are outside the managed
stability contract.

See [Release candidate](docs/ReleaseCandidate.md) for the
compatibility policy and release gates.

## License

[BSD-3-Clause](LICENSE). SDL is separately licensed by its upstream
authors.
