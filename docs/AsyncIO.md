# Asynchronous I/O and background operations

The library binds SDL's asynchronous file API, separate from the synchronous
`SDL3.IOStream` API. SDL owns the background execution mechanism. It
may use an OS asynchronous I/O facility or a native worker pool.
No background worker enters the Idris or Chez Scheme runtime.

Import `SDL3.AsyncIO` or the `SDL3` umbrella module. Use
`prepareMain` before creating a managed queue. No video or audio
subsystem is necessary.

## Queues and file ownership

`withAsyncQueue` owns an SDL completion queue and all file handles
opened through it. Specify the maximum outstanding task count (1–1024),
the budget for native transfer buffers (1 byte–1 GiB), and the maximum
number of simultaneously usable file handles (1–256).

```idris
withAsyncQueue (MkAsyncQueueLimits 16 1048576 4) $ \queue =>
  -- Submit and receive work within this scope.
  pure (Right ())
```

The corresponding `asyncQueueStats` snapshot counts both unharvested
tasks and completions currently borrowed by callbacks. A slot and
its reserved transfer bytes are released only when the receiver returns.
A queue at its task limit rejects new submissions without waiting,
including explicit close submissions. Harvest a completion and try again
if capacity is exhausted.

`openAsyncFile` is synchronous. Its access-indexed modes are:

| Mode | Access |
| --- | --- |
| `AsyncReadFile` | Read existing file |
| `AsyncWriteFile` | Create/truncate and write |
| `AsyncUpdateFile` | Read/write existing file |
| `AsyncTruncateFile` | Create/truncate and read/write |

Unlike synchronous IOStreams, async file operations specify their
offsets explicitly and do not support append modes. The synchronous
`asyncFileSize` query reflects the native file at the time of the
call, not uncompleted writes. Every file and request has a monotonically
assigned queue-local identifier. Handles cannot be submitted to another
queue. All aliases reject use after their file or queue closes.

## Submission

| Operation | Semantics |
| --- | --- |
| `submitAsyncRead` | Nonempty explicit-offset read into native storage |
| `submitAsyncReadAll` | Read current nonempty size up to a caller maximum |
| `submitAsyncWrite` | Copy a checked buffer range before queuing the write |
| `submitAsyncClose` | Close after preceding tasks on the file |
| `unsafeSubmitAsyncLoadFile` | SDL convenience whole-file load |

The returned `AsyncRequestID` means the task was **submitted**, not
that it completed successfully. Submission failure returns `SDLError`
and does not occupy a slot. All managed transfer offsets and counts are
checked before narrowing to native integers. Ordinary read and write
requests must be nonempty. The queue reserves the requested capacity,
regardless of how many bytes actually transfer.

Write source storage is copied synchronously before submission, so
the caller can mutate or release its original `ByteBuffer` immediately.
The native write copy and read allocation are retained until SDL
finishes the task. No GC address or Idris closure is retained.

For bounded whole-file reads, open the file and use
`submitAsyncReadAll` with an explicit maximum. The size query is not
a snapshot, so a file can change before the transfer. Empty files can
be handled separately using the size query or a trusted convenience load.
`unsafeSubmitAsyncLoadFile` uses SDL's own allocation without a size
limit, including a trailing NUL byte that is not part of the payload.
It occupies a task slot but **bypasses the byte budget**. It must only
be used with trusted, bounded file sizes.

## Receiving outcomes

`pollAsyncIO` does not block. `waitAsyncIO` accepts a bounded
millisecond timeout (0–2147483647), where zero means polling.
Both return `Either SDLError (Maybe a)`, running the supplied receiver
only if one completion was obtained. Nothing can represent an empty queue,
a timeout or an early wake. A reported SDL error becomes a Left result.
Actual task failure and cancellation are distinct completion statuses.

```idris
pollAsyncIO queue $ \completion =>
  pure (Right (asyncOutcome completion))
```

`AsyncOutcome` is pure copied metadata: request ID, optional file ID,
kind (read/write/close/load), result, offset, requested/transferred byte
counts and optional SDL diagnostic. Completion order is not guaranteed.
Match request IDs rather than relying on submission order. A read may
transfer fewer bytes than requested, including at end-of-file. Treat
failure or cancellation as an unsuccessful result, not as a short success.
SDL diagnostics may be unavailable on a background failure.

While receiving a successful read or load, use `copyAsyncRead` to copy
a subrange of the valid transferred bytes to a caller-owned buffer:

```idris
waitAsyncIO queue 1000 $ \completion =>
  withBytes 4 $ \dest =>
    copyAsyncRead completion 0 dest (fullIORange 4)
```

This fails if fewer than four bytes were transferred. The native pointer
never escapes the receiver. The completion handle is invalidated and
the storage released after the receiver returns, on either Left or Right.
The pure metadata can be retained.

## Close and shutdown

Closing a file is itself an asynchronous task. SDL orders it after
the preceding operations on that file. A successful submission immediately
invalidates the file ID, but the completion may report failure later.
Request flushing for important writes. Check the close result separately
from the write result. Overlapping writes or reads concurrent with writes
require explicit application ordering.

A queue scope exits by submitting close operations for any remaining
files (requesting flush for writable files), waiting on pending work,
then destroying the SDL queue **before** releasing unharvested transfer
memory. SDL frees unharvested convenience-load buffers on queue destruction.
Unobserved task failures and cleanup failures propagate as a structured
error. When both the user action and cleanup fail, the user action error
is primary and includes the cleanup failure.

Scope exit may block until native work completes. SDL does not expose
general task cancellation in this API. Signaling a queue wakes waiters,
not tasks. Finite public waits are not deadlines for queue destruction.
If close submission fails, cleanup drains and retries once. If it fails
again, the queue reports cleanup failure. SDL has no synchronous
fallback close/free for that file, so the inaccessible native handle
may remain allocated in this exceptional case. The binding never frees
a buffer while SDL may still use it.

Managed handles are main-thread confined.
SDL executes the file operations in the background, while Idris
submits and receives work on the owning thread. Raw shim calls require
manual lifetime coordination. No arbitrary Idris worker entry, shared
managed queue, custom async storage backend or forced cancellation is
provided by the managed API. For arbitrary background native tasks see
[Threading.md](Threading.md).

## Tests and example

```sh
pack run sdl3-asyncio-example
make -C support test-async
make -C support test
cd test
pack cleanbuild && pack run
```

The standalone fixture defers transfers until completion or queue
destruction to catch premature frees and source-buffer retention.
The native and Idris integration suites exercise real SDL when installed.
