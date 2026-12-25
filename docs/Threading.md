# Threading, synchronization and atomic operations

The library exposes SDL's native synchronization APIs without introducing
managed callbacks on SDL-owned threads. Import `SDL3.Threading` directly
or use the `SDL3` umbrella module. No SDL video or audio subsystem is
required. Call `prepareMain` before using managed scopes.

## Threads

| API | Purpose |
| --- | --- |
| `withNativeThread` | Start a bounded native delay/status job |
| `joinNativeThread` | Wait for completion and read a signed 32-bit result |
| `nativeThreadState` | Query unknown, alive, detached, complete or joined |
| `nativeThreadID`, `nativeThreadName` | Query identity before joining |
| `currentThreadID`, `currentThreadName` | Query the calling OS thread |
| `setCurrentThreadPriority` | Request a native OS thread priority |
| `unsafeWithNativeThread` | Run an explicitly native C extension entry |

Thread creation, joins and handle inspection use the main-thread resource
model. Cleanup joins an unjoined worker on both returned success and
failure, before freeing the control block. Repeated joins within the
scope return the cached status, including negative statuses. Joined
workers no longer expose a live SDL thread ID or name, and escaped
handles return structured errors. Detached workers are deliberately
not supported by the managed API. Never assume a worker has completed
until its join returns.

Current-thread name discovery requires SDL 3.6 headers and runtime.
With SDL 3.4 builds, `currentThreadName` returns `Nothing`.
Worker names are supported on the SDL 3.4 baseline.

## Synchronization

| Resource | Operations |
| --- | --- |
| `Mutex` | Scoped lock, nonblocking try-lock |
| `RWLock` | Scoped read/write lock, nonblocking try-locks |
| `Semaphore` | Signal, try-wait, finite timed wait, snapshot count |
| `Condition` | Signal, broadcast, finite timed wait with a mutex guard |
| `SpinLock` | Scoped nonblocking acquisition for short critical sections |

The managed mutex is non-recursive even though SDL mutexes are recursive.
A condition wait requires a live `MutexGuard` from `withMutexLock` or
`tryWithMutexLock`, ensuring the mutex is acquired exactly once by
managed code. SDL releases the mutex during the wait and reacquires it
before returning. Always recheck the predicate in a loop, since waking
does not guarantee that the condition is satisfied. Escaped guards are
invalidated at unlock. Nested acquisitions and RW read-to-write upgrades
return errors instead of risking a deadlock.

The try-lock functions return `Right Nothing` when the native lock
would block and `Right (Just value)` on acquisition. Timed semaphore
and condition waits return `Right False` on timeout. Timeouts are
validated against the signed SDL millisecond range. Indefinite waits
and blocking spinlock acquisition are available at the raw layer only.

```idris
withSemaphore 0 $ \sem =>
  withSemaphoreSignalWorker sem "signal" 10 $ \worker => do
    acquired <- waitSemaphoreTimeout sem 5000
    case acquired of
      Left err => pure (Left err)
      Right False => pure (Left (MkSDLError "wait" "Timed out"))
      Right True => joinNativeThread worker
```

A semaphore worker can either signal after a bounded delay or wait
for a permit with a bounded timeout. A waiter returns 0 if it acquired
a permit and 1 if it timed out. The semaphore remains live until its
worker is joined. Worker delays and waits are limited to 60000 ms.
This is not an OS scheduling guarantee or an absolute join deadline.

## Atomic operations

`AtomicInt` and `AtomicU32` contain native 32-bit values. Each supports
load, exchange, compare-and-swap and fetch-add. Both addition variants
use SDL CAS loops for defined modulo-2^32 arithmetic, including signed
wraparound. Exchange and addition return the **previous** value.
CAS returns a Boolean and does not return the observed value on mismatch.

```idris
withAtomicInt 0 $ \counter =>
  withAtomicIntWorker counter "increment" 10000 1 $ \worker => do
    result <- joinNativeThread worker
    case result of
      Left err => pure (Left err)
      Right _ => getAtomicInt counter
```

An atomic worker performs at most ten million additions; the native
cell remains live until the worker joins. Multiple nested worker scopes
can borrow the same cell and update it concurrently. The CAS operations
have SDL's native synchronization semantics. The raw acquire and release
barriers apply to native memory access; they are not a guarantee about
compiler or GC ordering of managed Idris values.

The `unsafeWithAtomicPointer` family provides load, exchange and CAS
on a non-owning native pointer. Null is a valid value. Pointees are
never freed by the cell; the caller owns their lifetime and must address
ABA and memory reclamation as needed. Do not store Scheme/GC pointers.

## Thread-local storage

The binding uses one lazily allocated SDL TLS key for an optional
`Bits64` value per OS thread. `setThreadLocalValue`,
`getThreadLocalValue` and `clearThreadLocalValue` operate on the
calling native thread, not a logical or migrating task. Zero and the
full unsigned 64-bit range are supported. The cell is reused on
subsequent assignments, and its native destructor frees it at SDL
thread exit. Clearing a value does not clean up unrelated SDL TLS.
Multiple application-defined TLS keys and managed TLS destructors are
not exposed by the managed API.

## Foreign interoperability and ownership

Use Idris2's runtime-supported threading facilities for arbitrary
Idris IO actions. The managed resource slots in this library remain
main-thread confined, including these synchronization handles.
Passing a managed handle to a different Idris thread does not make it
a thread-shareable resource. Use the explicit native borrowing API
(`unsafeBorrowMutex`, `unsafeBorrowRWLock`, `unsafeBorrowSemaphore`,
`unsafeBorrowCondition`, `unsafeBorrowAtomicInt`, and related operations)
or `SDL3.Raw` for native interoperability subject to manual ownership.

C extensions can fill the following descriptor from the generated header:

```c
typedef struct IdrisSDLNativeTask {
    SDL_ThreadFunction entry;
    void *userdata;
} IdrisSDLNativeTask;
```

Pass its native address to `unsafeWithNativeThread`. The descriptor
is copied synchronously; the function and its userdata must remain
valid until the join, and must not refer to movable or unrooted managed
data. The entry must be a C function with SDL's calling convention.
Do not pass a Scheme callback trampoline. Never start work that cannot
safely be joined, or join while holding a lock that the worker needs.

Raw and borrowed pointers require external lifetime coordination:
join native users before returning from the owning scope, never destroy
a borrowed object, and never bypass a managed lock guard with raw lock
operations. Raw functions can be called from SDL-compatible threads
where SDL permits it, but the library does not provide cross-thread
resource-slot refcounting or general Idris task cancellation. Scope
cleanup is guaranteed for returned `Either` results, not arbitrary
runtime termination or exceptions.

## Running checks

```sh
pack run sdl3-threading-example
make -C support test-threads
make -C support test
cd test
pack cleanbuild && pack run
```

The standalone `test-threads` target tests the C bridge with a
pthread-backed SDL mock and does not need SDL development files.
The native and Idris integration suites use real SDL when installed.
