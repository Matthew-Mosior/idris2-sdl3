module ThreadingChecks

import SDL3
import System

%default covering

||| Extracts a successful result or terminates the integration test.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Requires a structured failure.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected threading failure"

||| Checks a threading assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: threading " ++ label)

||| Waits for native thread identity publication with bounded retries.
|||
awaitWorkerID : Nat -> NativeThread -> IO Bits64
awaitWorkerID Z worker = ok !(nativeThreadID worker)
awaitWorkerID (S retries) worker = do
  workerID <- ok !(nativeThreadID worker)
  if workerID /= 0 then pure workerID else do
    delay 1
    awaitWorkerID retries worker

||| Checks thread state, cached join status, name and bounded jobs.
|||
threadChecks : IO ()
threadChecks = do
  assert "current ID" (!currentThreadID /= 0)
  bad !(withNativeThread "" 0 0 (\_ => pure (Right ())))
  bad !(withNativeThread "oversized" 60001 0 (\_ => pure (Right ())))
  escaped <- ok !(withNativeThread "sdl3-status" 1 (-23) $ \worker => do
    assert "worker name" (!(ok !(nativeThreadName worker)) == Just "sdl3-status")
    bad !shutdown
    assert "signed status" (!(ok !(joinNativeThread worker)) == -23)
    assert "cached join" (!(ok !(joinNativeThread worker)) == -23)
    state <- ok !(nativeThreadState worker)
    case state of
      ThreadJoined => pure ()
      _ => die "Expected joined thread state"
    pure (Right worker))
  bad !(joinNativeThread escaped)
  bad !(withNativeThread {a = ()} "failure cleanup" 1 0 (\_ => pure (Left (MkSDLError "test" "intentional"))))

||| Checks lock scope, rejected recursion, guard expiry and timed condition waits.
|||
lockChecks : IO ()
lockChecks = do
  escaped <- ok !(withMutex $ \mutex => do
    bad !(withMutexLock {a = ()} mutex (\_ => pure (Left (MkSDLError "test" "intentional"))))
    guard <- ok !(withMutexLock mutex $ \guard => do
      bad !(withMutexLock mutex (\_ => pure (Right ())))
      ok !(withCondition $ \cond => do
        _ <- ok !(waitConditionTimeout cond guard 0)
        bad !(waitConditionTimeout cond guard 2147483648)
        ok !(signalCondition cond)
        ok !(broadcastCondition cond)
        pure (Right ()))
      pure (Right guard))
    ok !(withCondition $ \cond => do
      bad !(waitConditionTimeout cond guard 0)
      pure (Right ()))
    acquired <- ok !(tryWithMutexLock mutex (\_ => pure (Right 42)))
    assert "mutex released" (acquired == Just (the Nat 42))
    pure (Right mutex))
  bad !(withMutexLock escaped (\_ => pure (Right ())))
  ok !(withRWLock $ \lock => do
    ok !(withReadLock lock $ do
      bad !(withWriteLock lock (pure (Right ())))
      pure (Right ()))
    bad !(withWriteLock {a = ()} lock (pure (Left (MkSDLError "test" "intentional"))))
    assert "rw write released" (!(ok !(tryWithWriteLock lock (pure (Right True)))) == Just True)
    assert "rw read released" (!(ok !(tryWithReadLock lock (pure (Right True)))) == Just True)
    pure (Right ()))
  ok !(withSpinLock $ \lock => do
    held <- ok !(tryWithSpinLock lock $ do
      bad !(tryWithSpinLock lock (pure (Right ())))
      pure (Right True))
    assert "spinlock" (held == Just True)
    assert "spinlock released" (!(ok !(tryWithSpinLock lock (pure (Right True)))) == Just True)
    pure (Right ()))

||| Checks permit accounting, timeouts and native worker coordination.
|||
semaphoreChecks : IO ()
semaphoreChecks = do
  escaped <- ok !(withSemaphore 0 $ \sem => do
    assert "empty" (not !(ok !(tryWaitSemaphore sem)))
    assert "timeout" (not !(ok !(waitSemaphoreTimeout sem 0)))
    bad !(waitSemaphoreTimeout sem 2147483648)
    ok !(withSemaphoreSignalWorker sem "signal" 1 $ \worker => do
      assert "signal worker" (!(ok !(waitSemaphoreTimeout sem 5000)))
      assert "signal status" (!(ok !(joinNativeThread worker)) == 0)
      pure (Right ()))
    ok !(withSemaphoreWaitWorker sem "wait" 10000 $ \worker => do
      parentID <- currentThreadID
      workerID <- awaitWorkerID 1000 worker
      assert "worker ID" (workerID /= 0 && workerID /= parentID)
      ok !(signalSemaphore sem)
      assert "wait status" (!(ok !(joinNativeThread worker)) == 0)
      assert "joined worker ID unavailable" (!(ok !(nativeThreadID worker)) == 0)
      pure (Right ()))
    ok !(withSemaphoreWaitWorker sem "timeout" 0 $ \worker => do
      assert "wait timeout status" (!(ok !(joinNativeThread worker)) == 1)
      pure (Right ()))
    assert "no permits" (!(ok !(semaphoreValue sem)) == 0)
    pure (Right sem))
  bad !(signalSemaphore escaped)

||| Checks exact atomic return values, wrapping, contention and alias invalidation.
|||
atomicChecks : IO ()
atomicChecks = do
  escaped <- ok !(withAtomicInt (-2) $ \cell => do
    assert "signed exchange" (!(ok !(setAtomicInt cell 5)) == -2)
    assert "signed CAS mismatch" (not !(ok !(compareAndSwapAtomicInt cell 4 8)))
    assert "signed CAS match" (!(ok !(compareAndSwapAtomicInt cell 5 8)))
    assert "signed add" (!(ok !(addAtomicInt cell (-3))) == 8)
    _ <- ok !(setAtomicInt cell 2147483647)
    assert "signed wrap previous" (!(ok !(addAtomicInt cell 1)) == 2147483647)
    assert "signed wrap result" (!(ok !(getAtomicInt cell)) == -2147483648)
    _ <- ok !(setAtomicInt cell 0)
    ok !(withAtomicIntWorker cell "add-a" 20000 1 $ \first => do
      ok !(withAtomicIntWorker cell "add-b" 20000 1 $ \second => do
        _ <- ok !(addAtomicInt cell 2)
        assert "second status" (!(ok !(joinNativeThread second)) == 0)
        pure (Right ()))
      assert "first status" (!(ok !(joinNativeThread first)) == 0)
      pure (Right ()))
    assert "contended sum" (!(ok !(getAtomicInt cell)) == 40002)
    bad !(withAtomicIntWorker cell "oversized" 10000001 1 (\_ => pure (Right ())))
    bad !(withAtomicIntWorker {a = ()} cell "failure-join" 1000 1
            (\_ => pure (Left (MkSDLError "test" "intentional"))))
    assert "joined on failure" (!(ok !(getAtomicInt cell)) == 41002)
    pure (Right cell))
  bad !(getAtomicInt escaped)
  ok !(withAtomicU32 4294967295 $ \cell => do
    assert "unsigned add previous" (!(ok !(addAtomicU32 cell 2)) == 4294967295)
    assert "unsigned wrap" (!(ok !(getAtomicU32 cell)) == 1)
    assert "unsigned CAS" (!(ok !(compareAndSwapAtomicU32 cell 1 3)))
    assert "unsigned exchange" (!(ok !(setAtomicU32 cell 9)) == 3)
    pure (Right ()))
  ok !(withAtomicInt 1 $ \first =>
    withAtomicInt 2 $ \second =>
      unsafeBorrowAtomicInt first $ \p =>
        unsafeBorrowAtomicInt second $ \q =>
          unsafeWithAtomicPointer p $ \cell => do
            assert "pointer CAS mismatch" (not !(ok !(unsafeCompareAndSwapAtomicPointer cell q p)))
            assert "pointer CAS match" (!(ok !(unsafeCompareAndSwapAtomicPointer cell p q)))
            previous <- ok !(unsafeSetAtomicPointer cell p)
            assert "pointer exchange" (!(ok !(unsafeCompareAndSwapAtomicPointer cell p previous)))
            assert "pointer restored" (!(ok !(unsafeCompareAndSwapAtomicPointer cell q p)))
            observed <- ok !(unsafeGetAtomicPointer cell)
            assert "pointer load" (!(ok !(unsafeCompareAndSwapAtomicPointer cell observed q)))
            pure (Right ()))
  memoryBarrierAcquire
  memoryBarrierRelease

||| Checks full-width thread-local values including zero and clearing.
|||
tlsChecks : IO ()
tlsChecks = do
  clearThreadLocalValue
  assert "TLS empty" (!getThreadLocalValue == Nothing)
  ok !(setThreadLocalValue 0)
  assert "TLS zero" (!getThreadLocalValue == Just 0)
  ok !(setThreadLocalValue 18446744073709551615)
  assert "TLS full width" (!getThreadLocalValue == Just 18446744073709551615)
  clearThreadLocalValue
  assert "TLS cleared" (!getThreadLocalValue == Nothing)

||| Executes thread and synchronization tests without device dependencies.
|||
export
threadingChecks : IO ()
threadingChecks = do
  threadChecks
  lockChecks
  semaphoreChecks
  atomicChecks
  tlsChecks
