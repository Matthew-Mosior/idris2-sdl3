module SDL3.Threading

import Data.IORef
import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Memory
import SDL3.Internal.Resource
import SDL3.Raw

%default total

||| A joinable native worker. Aliases are invalidated when its scope ends.
|||
export
data NativeThread = MkNativeThread (Resource AnyPtr)

||| Stable states of an owned native worker.
|||
public export
data NativeThreadState = ThreadUnknown | ThreadAlive | ThreadDetached | ThreadComplete | ThreadJoined

||| Priority of the calling OS thread.
|||
public export
data ThreadPriority = ThreadLow | ThreadNormal | ThreadHigh | ThreadTimeCritical

||| A non-recursive managed mutex.
|||
export
data Mutex = MkMutex (Resource AnyPtr) (IORef Bool)

||| Evidence of a live, exactly-once mutex acquisition.
|||
export
data MutexGuard = MkMutexGuard (Resource AnyPtr)

||| An exclusively scoped reader/writer lock.
|||
export
data RWLock = MkRWLock (Resource AnyPtr) (IORef Bool)

||| A native counting semaphore.
|||
export
data Semaphore = MkSemaphore (Resource AnyPtr)

||| A native condition variable.
|||
export
data Condition = MkCondition (Resource AnyPtr)

||| An SDL native signed 32-bit atomic.
|||
export
data AtomicInt = MkAtomicInt (Resource AnyPtr)

||| An SDL native unsigned 32-bit atomic.
|||
export
data AtomicU32 = MkAtomicU32 (Resource AnyPtr)

||| An atomic cell holding a non-owning native pointer.
|||
export
data AtomicPointer = MkAtomicPointer (Resource AnyPtr)

||| A native spinlock for short, nonblocking critical sections.
|||
export
data SpinLock = MkSpinLock (Resource AnyPtr) (IORef Bool)

||| Runs a native operation and wraps its result.
|||
nativeResult : Resource AnyPtr -> String -> (AnyPtr -> PrimIO a) -> IO (Either SDLError a)
nativeResult resource op action = useResource op resource (\ptr => Right <$> primIO (action ptr))

||| Runs an acquired native worker and joins it before releasing its borrowed data.
|||
withWorker : PrimIO AnyPtr -> (NativeThread -> IO (Either SDLError a)) -> IO (Either SDLError a)
withWorker acquire action =
  withResource (openNative "SDL_CreateThread" acquire)
               (\ptr => primIO (prim__threadDestroy ptr))
               (action . MkNativeThread)

||| Starts a native worker that returns a signed status after a bounded delay.
||| No Idris closure is executed on the worker.
|||
export
withNativeThread : String -> Nat -> Int32 -> (NativeThread -> IO (Either SDLError a)) -> IO (Either SDLError a)
withNativeThread name ms status action =
  if ms > 60000 then pure (Left (MkSDLError "withNativeThread" "Delay exceeds 60000 ms"))
  else withWorker (prim__threadStartStatus name (cast ms) (cast status)) action

||| Starts a C extension task described by an IdrisSDLNativeTask in the shim header.
||| The descriptor must be valid during creation and userdata until the worker joins.
||| Never pass a managed callback, GC pointer, or work that cannot safely be joined.
|||
export
unsafeWithNativeThread : String -> AnyPtr -> (NativeThread -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithNativeThread name task = withWorker (prim__threadStartJob name 4 task 0 0)

||| Joins the worker and caches its result. Repeated joins return the same status.
|||
export
joinNativeThread : NativeThread -> IO (Either SDLError Int32)
joinNativeThread (MkNativeThread thread) = map (map cast) (nativeResult thread "SDL_WaitThread" prim__threadJoin)

||| Converts a stable shim state tag.
|||
decodeThreadState : Bits32 -> NativeThreadState
decodeThreadState 1 = ThreadAlive
decodeThreadState 2 = ThreadDetached
decodeThreadState 3 = ThreadComplete
decodeThreadState 4 = ThreadJoined
decodeThreadState _ = ThreadUnknown

||| Reads a worker state without joining.
|||
export
nativeThreadState : NativeThread -> IO (Either SDLError NativeThreadState)
nativeThreadState (MkNativeThread thread) = map (map decodeThreadState) (nativeResult thread "SDL_GetThreadState" prim__threadState)

||| Reads a worker ID before joining. Zero denotes an unavailable ID.
|||
export
nativeThreadID : NativeThread -> IO (Either SDLError Bits64)
nativeThreadID (MkNativeThread thread) = nativeResult thread "SDL_GetThreadID" prim__threadID

||| Copies the worker name before joining. Nothing denotes an unavailable name.
|||
export
nativeThreadName : NativeThread -> IO (Either SDLError (Maybe String))
nativeThreadName (MkNativeThread thread) = useResource "SDL_GetThreadName" thread $ \ptr =>
  Right <$> (primIO (prim__threadName ptr) >>= takeString)

||| Reads the calling OS thread ID.
|||
export
currentThreadID : IO Bits64
currentThreadID = primIO prim__currentThreadID

||| Copies the calling OS thread name if available.
|||
export
currentThreadName : IO (Maybe String)
currentThreadName = primIO prim__currentThreadName >>= takeString

||| Converts a thread priority to a stable shim tag.
|||
priorityTag : ThreadPriority -> Bits32
priorityTag ThreadLow = 0
priorityTag ThreadNormal = 1
priorityTag ThreadHigh = 2
priorityTag ThreadTimeCritical = 3

||| Changes the calling OS thread priority, subject to platform permissions.
|||
export
setCurrentThreadPriority : ThreadPriority -> IO (Either SDLError ())
setCurrentThreadPriority priority = check "SDL_SetCurrentThreadPriority" (prim__threadPriority (priorityTag priority))

||| Sets one binding-owned numeric value on the calling OS thread.
|||
export
setThreadLocalValue : Bits64 -> IO (Either SDLError ())
setThreadLocalValue value = check "SDL_SetTLS" (prim__tlsSetValue value)

||| Reads the binding-owned numeric value on the calling OS thread.
|||
export
getThreadLocalValue : IO (Maybe Bits64)
getThreadLocalValue = do
  cell <- primIO prim__tlsGetCell
  isNull <- primIO (prim__isNull cell)
  if isNull /= 0 then pure Nothing else Just <$> primIO (prim__tlsCellValue cell)

||| Clears the binding-owned numeric value without affecting other SDL TLS keys.
|||
export
clearThreadLocalValue : IO ()
clearThreadLocalValue = primIO prim__tlsClearValue

||| Brackets an owned native resource.
|||
withCell : String -> PrimIO AnyPtr -> (AnyPtr -> PrimIO ()) -> (Resource AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
withCell op create destroy = withResource (openNative op create) (\ptr => primIO (destroy ptr))

||| Creates a mutex and invalidates all aliases on scope exit.
|||
export
withMutex : (Mutex -> IO (Either SDLError a)) -> IO (Either SDLError a)
withMutex action = withCell "SDL_CreateMutex" prim__createMutex prim__destroyMutex $ \slot => do
  held <- newIORef False
  action (MkMutex slot held)

||| Brackets a non-recursive lock, rejecting nested acquisitions before SDL.
||| Nothing indicates a failed nonblocking acquisition.
|||
withLock : String -> Resource AnyPtr -> IORef Bool -> (AnyPtr -> PrimIO ()) -> (AnyPtr -> PrimIO ()) ->
           (AnyPtr -> PrimIO Bits32) -> Bool -> (Resource AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError (Maybe a))
withLock op slot held lock unlock tryLock nonblocking action = useResource op slot $ \ptr => do
  locked <- readIORef held
  case locked of
    True => pure (Left (MkSDLError op "Nested acquisition is not supported"))
    False => do
      acquired <- if nonblocking then (/= 0) <$> primIO (tryLock ptr)
                                  else do primIO (lock ptr)
                                          pure True
      case acquired of
        False => pure (Right Nothing)
        True => do
          writeIORef held True
          guard <- newResource ptr
          result <- action guard
          closeResource guard (\p => primIO (unlock p))
          writeIORef held False
          pure (map Just result)

||| Extracts the result of an unconditional acquisition.
|||
requiredLock : String -> Either SDLError (Maybe a) -> Either SDLError a
requiredLock _ (Left err) = Left err
requiredLock _ (Right (Just value)) = Right value
requiredLock op (Right Nothing) = Left (MkSDLError op "Lock was not acquired")

||| Acquires the mutex exactly once and releases it on returned success or failure.
|||
export
withMutexLock : Mutex -> (MutexGuard -> IO (Either SDLError a)) -> IO (Either SDLError a)
withMutexLock (MkMutex slot held) action = do
  result <- withLock "SDL_LockMutex" slot held prim__lockMutex prim__unlockMutex prim__tryLockMutex False (action . MkMutexGuard)
  pure (requiredLock "SDL_LockMutex" result)

||| Attempts a mutex acquisition without blocking.
|||
export
tryWithMutexLock : Mutex -> (MutexGuard -> IO (Either SDLError a)) -> IO (Either SDLError (Maybe a))
tryWithMutexLock (MkMutex slot held) action =
  withLock "SDL_TryLockMutex" slot held prim__lockMutex prim__unlockMutex prim__tryLockMutex True (action . MkMutexGuard)

||| Creates a reader/writer lock.
|||
export
withRWLock : (RWLock -> IO (Either SDLError a)) -> IO (Either SDLError a)
withRWLock action = withCell "SDL_CreateRWLock" prim__createRWLock prim__destroyRWLock $ \slot => do
  held <- newIORef False
  action (MkRWLock slot held)

||| Acquires an RW lock without allowing recursive locks or read-to-write upgrades.
|||
rwAcquire : Bool -> Bool -> RWLock -> IO (Either SDLError a) -> IO (Either SDLError (Maybe a))
rwAcquire writing attempt (MkRWLock slot held) action =
  withLock "SDL_LockRWLock" slot held
    (if writing then prim__lockWrite else prim__lockRead)
    prim__unlockRWLock (if writing then prim__tryLockWrite else prim__tryLockRead)
    attempt (\_ => action)

||| Acquires the read side of a reader/writer lock.
|||
export
withReadLock : RWLock -> IO (Either SDLError a) -> IO (Either SDLError a)
withReadLock lock action = requiredLock "SDL_LockRWLockForReading" <$> rwAcquire False False lock action

||| Acquires the write side of a reader/writer lock.
|||
export
withWriteLock : RWLock -> IO (Either SDLError a) -> IO (Either SDLError a)
withWriteLock lock action = requiredLock "SDL_LockRWLockForWriting" <$> rwAcquire True False lock action

||| Attempts to acquire the read side without blocking.
|||
export
tryWithReadLock : RWLock -> IO (Either SDLError a) -> IO (Either SDLError (Maybe a))
tryWithReadLock = rwAcquire False True

||| Attempts to acquire the write side without blocking.
|||
export
tryWithWriteLock : RWLock -> IO (Either SDLError a) -> IO (Either SDLError (Maybe a))
tryWithWriteLock = rwAcquire True True

||| Creates a counting semaphore with a fixed-width initial permit count.
|||
export
withSemaphore : Bits32 -> (Semaphore -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSemaphore initial action = withCell "SDL_CreateSemaphore" (prim__createSemaphore initial) prim__destroySemaphore (action . MkSemaphore)

||| Posts one permit.
|||
export
signalSemaphore : Semaphore -> IO (Either SDLError ())
signalSemaphore (MkSemaphore slot) = nativeResult slot "SDL_SignalSemaphore" prim__signalSemaphore

||| Attempts to acquire a permit without blocking.
|||
export
tryWaitSemaphore : Semaphore -> IO (Either SDLError Bool)
tryWaitSemaphore (MkSemaphore slot) = map (map (/= 0)) (nativeResult slot "SDL_TryWaitSemaphore" prim__tryWaitSemaphore)

||| Reads the current permit count as a snapshot.
|||
export
semaphoreValue : Semaphore -> IO (Either SDLError Bits32)
semaphoreValue (MkSemaphore slot) = nativeResult slot "SDL_GetSemaphoreValue" prim__semaphoreValue

||| Checks an SDL signed millisecond timeout before narrowing.
|||
boundedTimeout : String -> Nat -> (Int64 -> IO (Either SDLError a)) -> IO (Either SDLError a)
boundedTimeout op ms action =
  if ms > 2147483647 then pure (Left (MkSDLError op "Timeout exceeds SDL Sint32"))
  else action (cast ms)

||| Waits for a permit up to a finite timeout. False denotes a timeout.
|||
export
waitSemaphoreTimeout : Semaphore -> Nat -> IO (Either SDLError Bool)
waitSemaphoreTimeout (MkSemaphore slot) ms = boundedTimeout "SDL_WaitSemaphoreTimeout" ms $ \timeout =>
  map (map (/= 0)) (nativeResult slot "SDL_WaitSemaphoreTimeout" (\ptr => prim__waitSemaphoreTimeout ptr timeout))

||| Starts a native worker that posts a permit after a delay.
||| The borrowed semaphore stays live through the worker's join.
|||
export
withSemaphoreSignalWorker : Semaphore -> String -> Nat -> (NativeThread -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSemaphoreSignalWorker (MkSemaphore slot) name ms action =
  if ms > 60000 then pure (Left (MkSDLError "withSemaphoreSignalWorker" "Delay exceeds 60000 ms"))
  else useResource "withSemaphoreSignalWorker" slot $ \ptr =>
    withWorker (prim__threadStartJob name 2 ptr (cast ms) 0) action

||| Starts a finite native semaphore waiter. Status 0 means acquired and 1 means timed out.
|||
export
withSemaphoreWaitWorker : Semaphore -> String -> Nat -> (NativeThread -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSemaphoreWaitWorker (MkSemaphore slot) name ms action =
  if ms > 60000 then pure (Left (MkSDLError "withSemaphoreWaitWorker" "Timeout exceeds 60000 ms"))
  else useResource "withSemaphoreWaitWorker" slot $ \ptr =>
    withWorker (prim__threadStartJob name 3 ptr (cast ms) 0) action

||| Creates a condition variable.
|||
export
withCondition : (Condition -> IO (Either SDLError a)) -> IO (Either SDLError a)
withCondition action = withCell "SDL_CreateCondition" prim__createCondition prim__destroyCondition (action . MkCondition)

||| Wakes one condition waiter.
|||
export
signalCondition : Condition -> IO (Either SDLError ())
signalCondition (MkCondition slot) = nativeResult slot "SDL_SignalCondition" prim__signalCondition

||| Wakes all condition waiters.
|||
export
broadcastCondition : Condition -> IO (Either SDLError ())
broadcastCondition (MkCondition slot) = nativeResult slot "SDL_BroadcastCondition" prim__broadcastCondition

||| Waits with a live, exactly-once mutex guard and reacquires it before returning.
||| Always recheck the protected predicate after waking, even on True.
|||
export
waitConditionTimeout : Condition -> MutexGuard -> Nat -> IO (Either SDLError Bool)
waitConditionTimeout (MkCondition cond) (MkMutexGuard mutex) ms =
  boundedTimeout "SDL_WaitConditionTimeout" ms $ \timeout =>
    useResource "SDL_WaitConditionTimeout" mutex $ \m =>
      map (map (/= 0)) (nativeResult cond "SDL_WaitConditionTimeout" (\c => prim__waitConditionTimeout c m timeout))

||| Creates an initially unlocked native spinlock.
|||
export
withSpinLock : (SpinLock -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSpinLock action = withCell "SDL spinlock" prim__createSpinLock prim__free $ \slot => do
  held <- newIORef False
  action (MkSpinLock slot held)

||| Attempts a short spinlock critical section without blocking.
||| The action must not block, wait, or perform expensive work.
|||
export
tryWithSpinLock : SpinLock -> IO (Either SDLError a) -> IO (Either SDLError (Maybe a))
tryWithSpinLock (MkSpinLock slot held) action =
  withLock "SDL_TryLockSpinlock" slot held prim__lockSpinLock prim__unlockSpinLock prim__tryLockSpinLock True (\_ => action)

||| Creates a scoped AtomicInt cell.
|||
export
withAtomicInt : Int32 -> (AtomicInt -> IO (Either SDLError a)) -> IO (Either SDLError a)
withAtomicInt initial action = withCell "SDL AtomicInt" (prim__createAtomicInt (cast initial)) prim__free (action . MkAtomicInt)

||| Loads the atomic value.
|||
export
getAtomicInt : AtomicInt -> IO (Either SDLError Int32)
getAtomicInt (MkAtomicInt slot) = map (map cast) (nativeResult slot "SDL_GetAtomicInt" prim__getAtomicInt)

||| Exchanges the atomic value and returns the previous value.
|||
export
setAtomicInt : AtomicInt -> Int32 -> IO (Either SDLError Int32)
setAtomicInt (MkAtomicInt slot) value = map (map cast) (nativeResult slot "SDL_SetAtomicInt" (\ptr => prim__setAtomicInt ptr (cast value)))

||| Atomically compares the expected value and replaces it on a match.
|||
export
compareAndSwapAtomicInt : AtomicInt -> Int32 -> Int32 -> IO (Either SDLError Bool)
compareAndSwapAtomicInt (MkAtomicInt slot) expected desired = map (map (/= 0)) (nativeResult slot "SDL_CompareAndSwapAtomicInt" (\ptr => prim__casAtomicInt ptr (cast expected) (cast desired)))

||| Atomically adds a delta and returns the previous value.
|||
export
addAtomicInt : AtomicInt -> Int32 -> IO (Either SDLError Int32)
addAtomicInt (MkAtomicInt slot) delta = map (map cast) (nativeResult slot "SDL_AddAtomicInt" (\ptr => prim__addAtomicInt ptr (cast delta)))

||| Creates a scoped AtomicU32 cell.
|||
export
withAtomicU32 : Bits32 -> (AtomicU32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
withAtomicU32 initial action = withCell "SDL AtomicU32" (prim__createAtomicU32 initial) prim__free (action . MkAtomicU32)

||| Loads the atomic value.
|||
export
getAtomicU32 : AtomicU32 -> IO (Either SDLError Bits32)
getAtomicU32 (MkAtomicU32 slot) = nativeResult slot "SDL_GetAtomicU32" prim__getAtomicU32

||| Exchanges the atomic value and returns the previous value.
|||
export
setAtomicU32 : AtomicU32 -> Bits32 -> IO (Either SDLError Bits32)
setAtomicU32 (MkAtomicU32 slot) value = nativeResult slot "SDL_SetAtomicU32" (\ptr => prim__setAtomicU32 ptr value)

||| Atomically compares the expected value and replaces it on a match.
|||
export
compareAndSwapAtomicU32 : AtomicU32 -> Bits32 -> Bits32 -> IO (Either SDLError Bool)
compareAndSwapAtomicU32 (MkAtomicU32 slot) expected desired = map (map (/= 0)) (nativeResult slot "SDL_CompareAndSwapAtomicU32" (\ptr => prim__casAtomicU32 ptr expected desired))

||| Atomically adds a delta and returns the previous value.
|||
export
addAtomicU32 : AtomicU32 -> Bits32 -> IO (Either SDLError Bits32)
addAtomicU32 (MkAtomicU32 slot) delta = nativeResult slot "SDL_AddAtomicU32" (\ptr => prim__addAtomicU32 ptr delta)

||| Runs a native worker performing at most ten million signed atomic additions.
||| The native cell is borrowed until the worker has joined.
|||
export
withAtomicIntWorker : AtomicInt -> String -> Nat -> Int32 -> (NativeThread -> IO (Either SDLError a)) -> IO (Either SDLError a)
withAtomicIntWorker (MkAtomicInt slot) name count delta action =
  if count > 10000000 then pure (Left (MkSDLError "withAtomicIntWorker" "Iteration count exceeds 10000000"))
  else useResource "withAtomicIntWorker" slot $ \ptr =>
    withWorker (prim__threadStartJob name 1 ptr (cast count) (cast delta)) action

||| Creates a non-owning atomic pointer cell. Never store a managed GC pointer.
|||
export
unsafeWithAtomicPointer : AnyPtr -> (AtomicPointer -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithAtomicPointer initial action = withCell "SDL atomic pointer" (prim__createAtomicPointer initial) prim__free (action . MkAtomicPointer)

||| Loads a non-owning pointer. The caller must ensure pointee validity.
|||
export
unsafeGetAtomicPointer : AtomicPointer -> IO (Either SDLError AnyPtr)
unsafeGetAtomicPointer (MkAtomicPointer slot) = nativeResult slot "SDL_GetAtomicPointer" prim__getAtomicPointer

||| Exchanges a non-owning pointer without changing pointee ownership.
|||
export
unsafeSetAtomicPointer : AtomicPointer -> AnyPtr -> IO (Either SDLError AnyPtr)
unsafeSetAtomicPointer (MkAtomicPointer slot) value = nativeResult slot "SDL_SetAtomicPointer" (\ptr => prim__setAtomicPointer ptr value)

||| Compares and swaps native pointers without changing pointee ownership.
|||
export
unsafeCompareAndSwapAtomicPointer : AtomicPointer -> AnyPtr -> AnyPtr -> IO (Either SDLError Bool)
unsafeCompareAndSwapAtomicPointer (MkAtomicPointer slot) expected desired = map (map (/= 0)) (nativeResult slot "SDL_CompareAndSwapAtomicPointer" (\ptr => prim__casAtomicPointer ptr expected desired))

||| Issues an acquire barrier in native code. Not a managed GC synchronization primitive.
|||
export
memoryBarrierAcquire : IO ()
memoryBarrierAcquire = primIO prim__memoryBarrierAcquire

||| Issues a release barrier in native code. Not a managed GC synchronization primitive.
|||
export
memoryBarrierRelease : IO ()
memoryBarrierRelease = primIO prim__memoryBarrierRelease

||| Borrows the native Mutex for a synchronous C operation.
||| Do not retain the pointer beyond the scope or destroy it. Join any native users
||| before returning. Raw lock operations must not interfere with managed guards.
|||
export
unsafeBorrowMutex : Mutex -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeBorrowMutex (MkMutex slot _) = useResource "unsafeBorrowMutex" slot

||| Borrows the native RWLock for a synchronous C operation.
||| Do not retain the pointer beyond the scope or destroy it. Join any native users
||| before returning. Raw lock operations must not interfere with managed guards.
|||
export
unsafeBorrowRWLock : RWLock -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeBorrowRWLock (MkRWLock slot _) = useResource "unsafeBorrowRWLock" slot

||| Borrows the native Semaphore for a synchronous C operation.
||| Do not retain the pointer beyond the scope or destroy it. Join any native users
||| before returning. Raw lock operations must not interfere with managed guards.
|||
export
unsafeBorrowSemaphore : Semaphore -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeBorrowSemaphore (MkSemaphore slot) = useResource "unsafeBorrowSemaphore" slot

||| Borrows the native Condition for a synchronous C operation.
||| Do not retain the pointer beyond the scope or destroy it. Join any native users
||| before returning. Raw lock operations must not interfere with managed guards.
|||
export
unsafeBorrowCondition : Condition -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeBorrowCondition (MkCondition slot) = useResource "unsafeBorrowCondition" slot

||| Borrows the native AtomicInt for a synchronous C operation.
||| Do not retain the pointer beyond the scope or destroy it. Join any native users
||| before returning. Raw lock operations must not interfere with managed guards.
|||
export
unsafeBorrowAtomicInt : AtomicInt -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeBorrowAtomicInt (MkAtomicInt slot) = useResource "unsafeBorrowAtomicInt" slot

||| Borrows the native AtomicU32 for a synchronous C operation.
||| Do not retain the pointer beyond the scope or destroy it. Join any native users
||| before returning. Raw lock operations must not interfere with managed guards.
|||
export
unsafeBorrowAtomicU32 : AtomicU32 -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeBorrowAtomicU32 (MkAtomicU32 slot) = useResource "unsafeBorrowAtomicU32" slot

||| Borrows the native AtomicPointer for a synchronous C operation.
||| Do not retain the pointer beyond the scope or destroy it. Join any native users
||| before returning. Raw lock operations must not interfere with managed guards.
|||
export
unsafeBorrowAtomicPointer : AtomicPointer -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeBorrowAtomicPointer (MkAtomicPointer slot) = useResource "unsafeBorrowAtomicPointer" slot

||| Borrows the native SpinLock for a synchronous C operation.
||| Do not retain the pointer beyond the scope or destroy it. Join any native users
||| before returning. Raw lock operations must not interfere with managed guards.
|||
export
unsafeBorrowSpinLock : SpinLock -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeBorrowSpinLock (MkSpinLock slot _) = useResource "unsafeBorrowSpinLock" slot
