# Resource management

## Current model

The library uses a real-world ref1 `F1 World` timer primitive, not
polymorphic state threading for SDL operations with visible side effects.

The high-level resource mechanism is deliberately conservative. A private
resource slot is a shared IORef containing either a live native handle or
Nothing. All property and byte-buffer accesses check SDL's main-thread
identity and check the slot. Closing invalidates the slot before release.

```mermaid
stateDiagram-v2
    [*] --> Live: acquisition succeeds
    Live --> Live: checked use
    Live --> Closed: invalidate then release
    Closed --> Closed: reject subsequent use
```

An alias that escapes its scope is permitted as an Idris value, but further
native access returns an error. Closing the same slot twice is harmless.
The safe APIs do not expose native pointers. Explicit unsafe interop
bridges in the window and byte-buffer modules are outside this guarantee.
Buffers have a static logical length and are indexed using Fin. The
allocator verifies that the length fits both uint64_t and native size_t.

Subsystem references are acquired once per distinct bit and released
following the action's returned result. SDL handles implicit dependencies.
Final shutdown is rejected while any managed resource or subsystem scope
is active.

## Limits

- This is runtime-checked scoped ownership, not a proof of uniqueness or a
  complete linear lifetime calculus.
- The protected resource APIs are main-thread-confined. The slots are not
  atomic and must not be operated on from multiple native threads.
- Cleanup occurs for both returned successful and failed results. It is
  not guaranteed for process termination, fatal Scheme exceptions or
  arbitrary cancellation. Idris2 IO does not supply a universally reliable
  native exception bracket for those cases.
- Raw calls can invalidate resources and violate the scope discipline.
  Do not manually destroy managed resources or call raw SDL_Quit within
  managed scopes. Global SDL state is shared with other libraries.
- The application must stay on its operating-system initial thread while
  executing the managed scopes. The desktop startup helper trusts its
  caller to invoke it on that thread.
- SDL errors are thread-local. Failure capture assumes the FFI call and
  subsequent error snapshot execute on the same native thread.
- Optional string results distinguish absent values from errors where
  the API provides checked diagnostics. In particular, property string
  reads return a structured failure on locking or allocation errors.
  Typed property defaults follow SDL's native fallback semantics.
- Native strings are null-terminated UTF-8. Embedded NUL is not supported.
- Retained native callbacks support deferred main-thread delivery.
  A synchronous, non-retained callback probe is also included.
  Direct Idris calls from native-created threads remain unsupported.

## Window lifetime

A window owns a video-subsystem reference for its entire scope. The
window resource is invalidated and destroyed before that reference is
released. Display modes are copied snapshots rather than borrowed
handles. See [Video.md](Video.md).

## Renderer and texture lifetime

A renderer is scoped within a window, and a texture within its owning
renderer. Nested scopes provide child-before-parent destruction and
invalidate escaped resource aliases. A native ownership check rejects
textures associated with another renderer, and scoped target selection
restores the previous target after the action returns. Streaming uploads
copy between a length-indexed buffer and a synchronous native lock.
See [Rendering.md](Rendering.md).

## Surface and palette lifetime

CPU surfaces and palettes use the same managed resource slots. An attached
palette is reference-counted by SDL independently of the original managed
Palette handle. CPU pixel copies lock and unlock synchronously in C and
never expose native pixel backing pointers through the safe operations.
Surface-derived textures and renderer readback surfaces are independent
owned resources. See [Surfaces.md](Surfaces.md).

## Event snapshot ownership

Native events are copied into independent Idris values. These snapshots
can outlive the native event queue operation without retaining a pointer
to temporary SDL event data. See [Events.md](Events.md) for snapshot
ownership and callback limitations.


## Device ownership

Joystick, gamepad, haptic and sensor scopes retain their subsystem
references, close their independently opened native handles and invalidate
all high-level aliases before returning. Haptic effects are scoped inside
their owning device, with an effect slot holding the corresponding native
parent pointer and effect ID. A haptic device opened from a joystick
closes before that joystick may leave its scope.

Virtual attachment scopes close the associated joystick before detachment.
They propagate a detach error on successful actions and preserve the
original error if both the action and detachment fail. Device IDs are
values, not owned handles, and can become stale following hotplug.
SDL's underlying device reference counting can keep devices alive for
other scopes or raw callers. This does not revive a closed managed alias.

The cleanup guarantee covers normal returned success and
failure, not an arbitrary exception or process termination.


## Audio ownership

Logical audio devices retain their audio subsystem reference. Nested
bound streams are destroyed before the parent device. Convenience device
streams own their logical device and SDL closes it on stream destruction.
Unbound conversion streams and decoded WAV data have independent scopes.
Queued audio is copied so the original managed buffer or WAV data may
be closed immediately after a successful transfer. No Idris callback is
retained by audio threads. See [Audio.md](Audio.md).


## GPU ownership

A GPU device retains its video subsystem reference and owns all GPU
window claims nested inside its callback. A claim also requires a live
window scope. The C shim prevents duplicate managed claims and rejects
conflicting SDL renderer ownership. The separate claim slot invalidates
all escaped aliases before releasing SDL's swapchain structure. Device
destruction follows claim release, and window destruction follows its
claim release. Configuration properties are temporary and device metadata
is copied without retaining the borrowed property group.

See [GPU.md](GPU.md) for device and claim configuration and
[GPUCommands.md](GPUCommands.md) for command and borrowed texture lifetimes.


## GPU resources

Buffers, textures, samplers and staging buffers use the same scoped
resource slots as GPU devices. The owning device is retained for the
resource scope, native device identity is checked before pairwise
operations, and staging pointers never escape native mapping.
Synchronous transfers wait on a fence before exposing their results.
See [GPUResources.md](GPUResources.md) for the transfer limitations.


## Shaders and pipelines

Graphics shaders are stage-indexed, and pipeline construction checks
both shader resource slots and owning device identity. A temporary
C descriptor holds all native arrays and is freed before the pipeline
callback begins. Both shader handles and the pipeline handle follow
the scoped alias invalidation model. See [GPUPipeline.md](GPUPipeline.md).


## Command and frame ownership

Command buffers and pass handles are invalidated before native end,
submit or cancellation. A borrowed swapchain texture belongs to its
acquiring command and is never released by the caller. Acquisition of
a non-null drawable makes cancellation invalid, even if recording
returns Left. The scope submits and waits in that case, preserving the
original error. A missing drawable cancels an empty command. Fence
callbacks are bracketed by a completion wait and release. See
[GPUCommands.md](GPUCommands.md) for managed binding restrictions.

## Compute ownership

Compute pipelines use device-owned resource slots. Compute passes borrow
the command buffer and its writable targets, and use the same active
pass guard as graphics recording. Read-only resources and pipelines are
checked for liveness before each dispatch. Pass aliases are invalidated
before the native pass ends. See [GPUCompute.md](GPUCompute.md) for
binding, synchronization and cycling constraints.

## I/O stream ownership

File and dynamic-memory streams own their native handles. Fixed
memory streams borrow an existing capacity-indexed byte buffer and
close before its outer scope ends. Closing invalidates the shared
slot before calling SDL_CloseIO. A native close failure is retained
rather than silently discarded. Transfer ranges are checked before
native access and nonempty transfers cannot alias the fixed backing
buffer. See [IOStreams.md](IOStreams.md) for access permissions,
partial transfer semantics and bounded loading.

## Filesystem ownership

Discovery copies borrowed SDL-owned strings and frees allocated
copies. Path information is a copied native snapshot. Directory
callbacks borrow temporary pointers only inside the synchronous
call, copying entry strings before running user code. The outer
enumeration scope keeps SDL live through callback completion.
Glob results own a single native string array and release it
as one allocation, including when decoding fails. No managed
filesystem result retains a native allocation. See [Filesystem.md](Filesystem.md).

## Storage container scopes

Title, user and file storage share the main-thread resource slot
used by other managed handles. The slot is invalidated before
SDL_CloseStorage, including when closing fails. A returned close
error is not discarded because user-storage backends may finalize
or flush a batch at this point. A callback error remains primary
if both callback and close fail. Container aliases and allocated
file buffers cannot be reused after their respective scopes return.
Storage readiness is checked without a spin-wait. See [Storage.md](Storage.md).

## Retained native callbacks

Callback scopes hold a main-thread resource slot and own the native
registration. Native producers do not call Idris or dereference
userdata. Registry lookup and enqueue are protected by a short
try-lock critical section, with loss telemetry for contended/full
queues. Cleanup invalidates managed aliases, detaches the unique
cookie, unregisters from SDL outside the lock and frees the ring.
Late native invocations cannot access a detached queue. Global
log/filter registrations must not be independently replaced through
raw SDL APIs, and audio registrations must be nested inside their
managed stream scope. See [Callbacks.md](Callbacks.md).

## Native threading scopes

Managed thread and synchronization handles retain the main-thread
resource-slot invariant. Finite native workers borrow their enclosing
semaphore or atomic cell and are joined before release. Native thread
control blocks cache the first join status and are freed only after
the worker ends. Mutex guards invalidate at unlock, reject recursive
acquisition and are required for condition waits. Native atomic pointer
cells do not own pointees. The unsafe C interoperability API requires
explicit lifetime coordination, including worker joins before borrowed
resources leave scope. See [Threading.md](Threading.md).

## Asynchronous I/O queue scopes

The native queue owns file IDs and pending tasks. Ordinary read buffers
and copied write buffers remain allocated until SDL returns their
completion or destroys the queue. Harvested buffers are scoped and
their aliases are invalidated before freeing. Successful async close
submission invalidates file IDs immediately. Cleanup submits closes
for open files, flushes writable files, drains unobserved tasks, and
destroys the queue before freeing remaining ordinary transfer buffers.
SDL owns unharvested whole-file-load buffers until the queue returns
or destroys them. Returned cleanup failures are reported, including
persistent close submission failure. See [AsyncIO.md](AsyncIO.md).

## Managed application lifecycle

The main-thread runner holds an Events subsystem reference and any
requested subsystem references throughout initialization, event and
iteration dispatch, and cleanup. Nested runners are rejected. Cleanup
receives the latest successful state and executes once after successful
initialization on every returned exit. Place scoped resource owners
around the runner, rather than allowing handles to escape their scopes
in the application state. Locale snapshots and returned native strings
are copied and released before returning. No SDL-native thread calls
an Idris closure. See [Lifecycle.md](Lifecycle.md).

## Camera and system-service scopes

Camera frames are duplicated before the native frame is returned to
SDL, so only an independent surface is exposed to managed callbacks.
Private environments, process tracking objects, shared libraries and
function slots invalidate their aliases on exit. Process tracking
cleanup does not terminate or wait for a child. Native function slots
are destroyed before their libraries. Clipboard snapshots and their
scoped copies are released after returned results. Limits on native
list and clipboard results are checked after SDL's own allocation.
See [RemainingAPI.md](RemainingAPI.md).

## Native compatibility and checked diagnostics

Managed initialization verifies the generated native shim identity and SDL
header/runtime compatibility. A raw scope release with no active scope
cannot wrap the native shutdown counter. This defensive check does not
make unbalanced manual scope manipulation safe.

Checked operations clear stale diagnostics before invoking SDL. Failure
capture remains thread-local and uses a fallback when SDL did not set an
error. Foundation property strings, names and selected C string inputs
are validated before crossing the FFI; out-of-range property floats are
rejected instead of narrowing to an invalid native float.
