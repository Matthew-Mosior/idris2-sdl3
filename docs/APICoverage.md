# API coverage

The managed API is organized by SDL subsystem and re-exported through
`SDL3`. The raw bindings use an explicit fixed-width ABI and native
enum mappings generated from a shared manifest, rather than hardcoded
SDL macros in Idris. SDL 3.4.0 or later within major version 3 is required.
There is no SDL2 compatibility layer.

The [public declaration inventory](CoreAPI.txt) records managed exports,
while the subsystem guides below explain usage, ownership and limitations.
Coverage is not exhaustive SDL parity.

## Core services

| Area | Coverage |
| --- | --- |
| Initialization | Main-thread preparation, subsystem scopes, shutdown guards |
| Diagnostics | Structured errors, native logging, hints, version and runtime compatibility |
| Application metadata | Typed metadata keys and platform discovery |
| Properties | Scoped typed string, numeric, boolean and float access |
| Memory | Length-indexed buffers, checked allocation and Fin indexing |
| Timing | Native ticks, performance counters, delays and realtime calendar conversion |
| Native interoperability | Generated C shim, explicit unsafe pointer bridges and a synchronous callback probe |

Core limitations include arbitrary property pointer manipulation,
property enumeration, retained timer registration and a complete
compile-time resource lifetime proof. See [ResourceManagement.md](ResourceManagement.md)
for runtime scope guarantees and [Callbacks.md](Callbacks.md) for supported
retained native notification sources.

## Video, graphics and input

| Guide | Managed coverage |
| --- | --- |
| [Windows and displays](Video.md) | Video drivers, window scopes, display modes, properties, sizing and fullscreen |
| [Rendering and textures](Rendering.md) | Scoped renderers, textures and targets, draws, triangle geometry, uploads and coordinate state |
| [Surfaces and pixels](Surfaces.md) | CPU surfaces, pixel formats, palettes, colorspaces, blits, BMP I/O and checked transfers |
| [Events and input](Events.md) | Copied typed event snapshots, queue operations, user events, keyboard and mouse state, IME and dispatch |
| [Input devices](Devices.md) | Joysticks, gamepads, touch, pen, haptics, sensors and virtual devices |
| [Audio](Audio.md) | Device enumeration, logical devices, PCM streams, conversion, queue transfers, WAV loading and notifications |

The guides describe limitations such as specialized planar transfers,
native graphics interoperability, advanced haptic effects, custom device
reports, gamepad binding introspection, channel maps, immediate audio
callbacks and hardware-specific behavior. SDL_image and SDL_mixer are
separate libraries and are not part of these bindings.

## GPU

| Guide | Managed coverage |
| --- | --- |
| [Devices and swapchains](GPU.md) | Backend selection and capabilities, managed window claims, swapchain configuration and idle waits |
| [Resources and transfers](GPUResources.md) | Buffers, textures, samplers, direction-indexed staging resources and checked synchronous copies |
| [Shaders and graphics pipelines](GPUPipeline.md) | Stage-indexed shaders, resource layouts, vertex input, rasterization, multisampling, blending and depth/stencil state |
| [Commands and presentation](GPUCommands.md) | Command buffers, render passes, owned and borrowed attachments, MSAA resolve, resource bindings, direct draws, fences and presentation |
| [Compute](GPUCompute.md) | Compute pipelines, writable and read-only bindings, uniforms, direct and indirect dispatch, sequential render and compute passes |

Shader translation and reflection, compressed/depth/MSAA transfers,
detached asynchronous submissions, indirect graphics draws, copy-pass
batching and general hazard analysis are outside the managed GPU API.
Backend and hardware support are required for individual capabilities.

## I/O and persistence

| Guide | Managed coverage |
| --- | --- |
| [Streams and serialization](IOStreams.md) | Access-indexed file and memory streams, bounded partial and exact transfers, seek/status/flush/close, endian-aware scalar serialization |
| [Filesystem](Filesystem.md) | Path discovery and metadata, file and directory mutations, synchronous callback enumeration and globbing |
| [Storage](Storage.md) | Title, user and generic file storage, readiness, remaining space, exact whole-file transfers, directory operations and globbing |
| [Asynchronous I/O](AsyncIO.md) | Bounded completion queues, queue-owned files, explicit-offset transfers, whole-file loads, timed waits and asynchronous close |

Custom native I/O and storage callback interfaces, file watching,
general task cancellation, alternative async backends and cross-thread
managed queue sharing are not provided.

## Runtime and platform services

| Guide | Managed coverage |
| --- | --- |
| [Callbacks](Callbacks.md) | Native event watches and filters, log capture, audio notifications, bounded queues and loss telemetry |
| [Threading](Threading.md) | Joinable native threads, numeric TLS, mutexes, RW locks, semaphores, conditions, spinlocks, atomics and memory barriers |
| [Lifecycle and platform](Lifecycle.md) | Managed desktop dispatch, host notifications, metadata, platform queries, CPU and memory, locales, power, URL opening, text clipboard, dialogs and Android queries |
| [Camera and system services](RemainingAPI.md) | Camera enumeration and copied frames, realtime calendar, private environments, process tracking, shared objects, binary clipboard, GUIDs, checksums and explicit random state |

Direct retained Idris callbacks on native-created threads, detached managed
threads, arbitrary TLS keys and destructors, native SDL-owned entry points,
immediate mobile callbacks, custom dialogs, JNI, runtime permission
requests, file dialogs, tray menus, pipe-based process I/O and retained
clipboard MIME providers are outside the managed API.

## Compatibility and verification

- [Resource ownership and safety](ResourceManagement.md)
- [Compatibility contract and release checks](ReleaseCandidate.md)
- [Validation and test coverage](Validation.md)

## References

- https://wiki.libsdl.org/SDL3/APIByCategory
- https://wiki.libsdl.org/SDL3/NonstandardStartup
- https://wiki.libsdl.org/SDL3/SDL_GetError
- https://idris2.readthedocs.io/en/stable/ffi/ffi.html
- https://github.com/stefan-hoeck/idris2-ref1
