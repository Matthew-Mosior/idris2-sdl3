# Retained callbacks and foreign interoperability

`SDL3.Callbacks` is publicly exported by `SDL3`. It provides
scoped registration of native callbacks and a managed, deferred
notification API for SDL event watches, log output and audio streams.
It also introduces synchronous, declarative native event filters.

SDL may invoke an event watch or an audio callback from threads other
than the one registering it. Directly retaining an Idris closure and
invoking it from an SDL-owned thread would require a separate Chez
runtime-entry and closure-rooting protocol. This implementation avoids
that hazard. It does not claim to support arbitrary cross-thread Idris
callback execution.

## Native producer and managed consumer

```
SDL thread -> native C trampoline -> bounded native FIFO
                                         |
                                         v
                          main-thread Idris poll / dispatch
```

The native callbacks do not allocate memory, block waiting for queue
space, call Idris, or retain SDL event, log or audio pointers. All
producer records are copied into preallocated storage. An opaque
non-reused integer registration cookie is passed as SDL userdata;
it is never dereferenced. The registry lock protects lookup and
enqueue against detachment. A late callback after deregistration
cannot look up a retired queue, even if the allocator reuses its
address.

The managed queue owns the registration through the existing
main-thread resource scope. On either returned success or failure,
it invalidates all managed aliases before native cleanup. The native
cleanup detaches the cookie first, releases the registry lock,
unregisters from SDL and frees the native ring. Native SDL calls are
never performed while the registry lock is held. The cleanup error
is surfaced, preserving an earlier callback-scope error if both fail.

The native callback functions and registry remain in the loaded shim.
Do not unload the shared library, mutate the callback registrations
through raw APIs, or shut down SDL while managed scopes are live.
Runtime exceptions are not caught by these returned-result scopes.

## Typed callback notices

```idris
public export
data CallbackSource = WatchEvents | CaptureLogs | AudioGet | AudioPut

public export
data CallbackNotice : CallbackSource -> Type where
  ObservedEvent : EventNotice -> CallbackNotice WatchEvents
  CapturedLog : LogNotice -> CallbackNotice CaptureLogs
  AudioRequested : AudioNotice -> CallbackNotice AudioGet
  AudioProvided : AudioNotice -> CallbackNotice AudioPut
```

The opaque `CallbackQueue source` type associates a queue with its
notification source. Event notifications contain the exact SDL event
type code and timestamp, including unknown future codes. They do not
copy the complete SDL event union or its borrowed pointer fields.
Use the established event queue API for detailed event payloads.

A log notice contains the signed category, raw native priority,
copied UTF-8 message and truncation flag. Messages are bounded to 511
bytes plus a terminator. Valid UTF-8 input is truncated on a
code-point boundary. The limit is in bytes, not characters.

An audio notice contains the two signed byte-count arguments supplied
by SDL, not an audio data pointer. The values are advisory in the
formats specified by SDL: get refers to input bytes, put to output
bytes.

## Registration and dispatch

| Function | Scope |
| --- | --- |
| `withEventWatch capacity` | Independent event watch, owns an event subsystem reference |
| `withLogCapture capacity` | Exclusive process-global log capture |
| `withAudioGetNotifications stream capacity` | One get registration per managed live stream |
| `withAudioPutNotifications stream capacity` | One put registration per managed live stream |

For example, in a main loop inside a watch scope:

```idris
withEventWatch 128 $ \watch =>
  dispatchCallbacks 32 watch $ \(ObservedEvent notice) => do
    putStrLn (show notice.eventType)
    pure (Right ())
```

The scope stays active until the callback action returns. Use
`pollCallback` for one optional notice, `drainCallbacks` for a bounded
list, or `dispatchCallbacks` for a bounded number of main-thread
Idris handlers. Dispatch stops on the first returned handler error,
leaving subsequent notices in the queue. A failed notice decoding
can consume that notice. A zero-item drain or dispatch performs no
queue access.

An event watch observes events but does not consume the application's
actual SDL events. Delivery also depends on SDL's rules concerning
disabled events, filters and the APIs used to enqueue events. Multiple
watches are independent.

Log capture replaces rather than chains the native output callback.
The binding restores the exact previous function and userdata on
scope exit if its registration is still current. It refuses nested
managed log captures, and it reports external replacement rather than
silently overwriting another owner's new log callback.

Audio registrations borrow a live managed stream, so the stream
cannot expire before the nested callback scope closes. Get and put
registrations are independent. There is no safe general callback
getter in this binding: audio stream callback configuration must
remain under exclusive managed ownership; do not replace it through
raw SDL calls. The native setter waits for in-progress stream
callbacks under SDL's own stream lock. Queue detachment happens
before calling that setter to avoid lock order inversion.

Audio notices are **deferred notifications**, not audio producers.
In particular the queued get notice cannot supply data to the same
native request that produced it. An application must proactively
feed its playback stream; this API does not provide a real-time audio
callback into the Scheme heap.

## Bounded memory and backpressure

The registry supports up to 32 simultaneous queue registrations.
Each queue has capacity between 1 and 4096 notices, selected before
registration. FIFO order is the order of successful enqueues, not
necessarily global chronological order across threads.

When a queue fills, the newest notification is dropped and the
queue's 64-bit saturating overflow counter increases. Producers use
a try-lock on the shared short registry critical section, so they
also drop a notification on contention rather than spin or block.
No per-queue pointer is consulted in the contention path. The
process-wide `callbackContentionDrops` counter records such attempts
modulo 2^32, including possible late callback attempts after scope
cleanup. It cannot attribute contention to individual queues.

`getCallbackStats` reports a coherent snapshot of queue capacity,
occupancy and overflow drops. No guarantee of lossless delivery or
hard real-time performance is made. This is a bounded notification
bridge, not an async-signal-handler API. Main-thread consumers may
briefly acquire the registry spinlock, but native producers never
wait for it.

## Event filters

```idris
public export
data EventFilterPolicy
  = DropEventType EventTypeCode
  | AllowEventType EventTypeCode
```

`withEventFilter policy action` acquires an event subsystem reference,
installs the policy for the action, and removes it on exit. The
filter's result must be synchronous in SDL; the native callback
compares the event type directly against an immutable scalar cookie.
No deferred Idris handler can decide whether an already arriving
event is admitted.

A pre-existing filter or nested managed filter is rejected rather
than silently replaced. An external replacement is reported during
cleanup and left intact. As with log capture, concurrently changing
the process-global registration from outside the binding is not
supported. SDL controls whether and how filter installation affects
queued events. Do not use this API as a security boundary or assume
that every event source flows through the filter, including
`SDL_PeepEvents` insertions.

## Validation and example

```sh
make verify
make -C support test-callbacks
make -C support test
cd test
pack cleanbuild
pack run
```

The standalone `test-callbacks` target compiles the same native bridge
with a mock SDL surface and uses a POSIX worker thread to stress
enqueue, concurrent detachment and deliberately late cookies. It
does not need SDL headers, and it does not replace the real SDL test.
The real native test uses SDL_CreateThread to deliver event and log
notifications from another thread, checks native filtering and log
restoration, and exercises offline audio notifications. Managed tests
check bounds, scope errors, closed aliases, typed notifications,
dispatch, filters, audio and UTF-8 copying without opening hardware.

```sh
pack run sdl3-callbacks-example
```

The example registers an event watch and log capture, dispatches
copied notifications and separately consumes the queued SDL event.
No device or window is required.

## Limitations

Direct retained Idris function pointers, general native userdata
ownership, fully synchronous managed event predicates, immediate
managed audio production, custom storage/stream callback tables and
application lifecycle callbacks need a stronger runtime integration
model. No raw foreign callback pointer is exposed by the
managed API.

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_AddEventWatch
- https://wiki.libsdl.org/SDL3/SDL_RemoveEventWatch
- https://wiki.libsdl.org/SDL3/SDL_SetEventFilter
- https://wiki.libsdl.org/SDL3/SDL_GetEventFilter
- https://wiki.libsdl.org/SDL3/SDL_SetLogOutputFunction
- https://wiki.libsdl.org/SDL3/SDL_GetLogOutputFunction
- https://wiki.libsdl.org/SDL3/SDL_LogOutputFunction
- https://wiki.libsdl.org/SDL3/SDL_SetAudioStreamGetCallback
- https://wiki.libsdl.org/SDL3/SDL_SetAudioStreamPutCallback
