# Event management

The public `SDL3.Events` and `SDL3.Input` modules are re-exported by
`SDL3`. They use the native SDL 3.4 API, not SDL2 event layouts.

## Event snapshots

An `Event` contains an exact `EventTypeCode`, the native nanosecond
timestamp, an `EventKind` and an `EventPayload`. The native shim reads the
appropriate member of the SDL event union and copies the relevant fields.
SDL owns temporary event strings such as text input and drop data. The
shim copies these and arrays of text candidates or MIME types before
returning to Idris, and Idris releases the snapshot after decoding.

The public values are independent of the queue and remain readable after
subsequent event operations or window destruction. Window and device IDs
are identifiers, not live resource handles. A zero window ID is
represented by `Nothing` where SDL permits an absent window.
Unknown events retain their timestamp and exact native type, but do not
expose uninterpreted bytes or pointers. Enum-like values for buttons,
axes, hats and device states retain their native numeric values.
The kind and payload are correlated by the decoder, not a dependent
index, and public constructors permit applications to construct values.

Supported families include:

- Quit, application lifecycle, locale and system theme.
- Display and window changes.
- Keyboard, physical/logical key codes, text input, IME composition and
  candidates, keyboard and mouse hotplug, and on-screen keyboard events.
- Mouse buttons, precise motion and wheel deltas.
- Joystick, gamepad, gamepad sensors and touchpads.
- Finger and pinch gestures, pen proximity, touch, motion, buttons and axes.
- Clipboard MIME changes and dropped files, text and positions.
- Audio and camera device changes, sensors and renderer reset/loss.
- Registered user events.

## Queue operations

All managed queue and input calls require the SDL main thread. Queue
operations additionally require the event subsystem, which video
initialization also enables.

| Operation | Behavior |
| --- | --- |
| `pumpEvents` | Pumps native events without removing them |
| `pollEvent` | Nonblocking removal of one event |
| `waitEvent` | Blocks until an event or native failure |
| `waitEventTimeout` | Bounded wait in milliseconds, with `Nothing` for no event |
| `peekEvent` | Nondestructive inspection of the first matching queued event |
| `getQueuedEvent` | Removes the first matching queued event without pumping |
| `countEvents`, `hasEvents` | Inspect the existing queue without pumping |
| `flushEvents` | Destructively removes all matching queued events |
| `setEventEnabled`, `eventEnabled` | Control native generation by exact event code |
| `pollEvents` | Polls at most a caller-supplied number of events |
| `dispatchEvents` | Handles at most a supplied number, stopping on error |
| `runEventLoop` | Waits and dispatches until the handler stops or fails |

Selections use `AllEvents`, `OnlyEvent` or inclusive `BetweenEvents`.
Use `eventKindCode` to obtain the native code for a known kind.
Queue inspection is not atomic with other callers. A zero-length bounded
operation does not touch SDL. The timeout validates the signed 32-bit
native range. SDL may wait longer than requested and its false return
from a timed wait does not reliably distinguish no event from failure.

SDL enables poll sentinels by default to prevent an event-draining loop
from running indefinitely when devices keep producing events.
`pollEvent` may return `Nothing` at the end of a native polling cycle
even if newer events are already queued behind the sentinel.
`pollEvents` and `dispatchEvents` stop at that boundary or their supplied
limit, whichever comes first. A subsequent polling cycle can retrieve
the newer events. Queue inspection and selective removal can skip the
internal sentinel, so they do not necessarily finish the poll cycle.
The binding preserves SDL's default behavior and does not change
`SDL_HINT_POLL_SENTINEL`.

If decoding an event encounters an allocation failure after SDL has removed
it, the event is not reinserted. An error from a bounded poll may likewise
occur after prior events have already been removed.

## User events

`registerUserEvent` allocates an opaque token for one native application
event type. `registeredEventCode` exposes its code for queue selection.
`pushUserEvent` accepts that token, an optional window ID and a signed
32-bit payload. `pushQuitEvent` posts a synthetic quit request.

The push result distinguishes `Queued` from `Filtered` when SDL returns
false without an error message. If SDL reports an error, the operation
returns `Left`. Existing raw native filters may set an error themselves.
Tokens must not be reused across SDL shutdown and reinitialization.

The library does not pass Idris closures or GC-managed pointers through
native user event data. Foreign pointer presence is reported in the
payload, never dereferenced or freed by the binding.

## Dispatch and input

An event-driven desktop program can use:

```idris
covering
loop : IO (Either SDLError ())
loop = runEventLoop () $ \_, event =>
  pure (Right (if event.kind == QuitRequested then Stop () else Continue ()))
```

Run it inside a `withSDL [Events]` or `withWindow` scope, after
`prepareMain`. The handler executes synchronously in Idris and may perform
ordinary IO, including rendering. A real-time simulation should use
bounded polling in its frame loop rather than blocking indefinitely.

Input functions copy key/scancode names, resolve strings into identifiers,
query modifier masks and bounded keyboard-state entries, and copy mouse
state. `getRelativeMouseState` consumes the accumulated relative motion.
Pump events before reading cached input state. Synthetic queue events
do not change SDL's actual keyboard or mouse state.

Text input is disabled by default. Use `startTextInput` and
`stopTextInput` with a live window, `textInputActive` to query it,
`clearComposition` to discard IME composition, and `setTextInputArea`
to position the IME relative to the window.

Run `pack run sdl3-events-example` from the repository root for a
persistent window that redraws on pointer movement or resize and exits
on Escape or close.

## Limitations

The library supports scoped native event watches and declarative native event
filters with deferred main-thread notification dispatch. See
[Callbacks.md](Callbacks.md). Direct synchronous Idris filters and
mobile lifecycle events that require immediate handling remain deferred.
See [Devices.md](Devices.md) for device opening, controller mappings and
haptics. Low-level mouse mode and clipboard data
transfer remain separate from event decoding.
Events and payload fields introduced after SDL 3.4.0 are not guaranteed
to have dedicated representations. The unknown-event fallback preserves
the exact type and timestamp.

SDL reference:

- https://wiki.libsdl.org/SDL3/SDL_Event
- https://wiki.libsdl.org/SDL3/SDL_HINT_POLL_SENTINEL
- https://wiki.libsdl.org/SDL3/SDL_PeepEvents
- https://wiki.libsdl.org/SDL3/SDL_PushEvent
- https://wiki.libsdl.org/SDL3/SDL_WaitEventTimeout
- https://wiki.libsdl.org/SDL3/README-migration
