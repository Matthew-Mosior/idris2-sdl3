module AsyncIOChecks

import Data.Fin
import SDL3
import System
import System.Directory

%default covering

||| Extracts a successful result or fails the test.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Requires a structured error.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected async I/O failure"

||| Checks an asynchronous I/O test assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: async I/O " ++ label)

||| Awaits one completion with bounded retries for early wakes.
|||
await : Nat -> AsyncQueue -> (AsyncCompletion -> IO (Either SDLError a)) -> IO a
await Z _ _ = die "Timed out waiting for async I/O completion"
await (S n) queue action = do
  result <- ok !(waitAsyncIO queue 1000 action)
  case result of
    Nothing => await n queue action
    Just value => pure value

||| Receives a callback failure with bounded retries for early wakes.
|||
awaitFailure : Nat -> AsyncQueue -> IO ()
awaitFailure Z _ = die "Timed out waiting for expected receiver failure"
awaitFailure (S n) queue = do
  result <- waitAsyncIO {a = ()} queue 1000 (\_ => pure (Left (MkSDLError "receiver" "intentional")))
  case result of
    Left err => assert "receiver error" (err.operation == "receiver")
    Right Nothing => awaitFailure n queue
    Right (Just ()) => die "Receiver failure lost"

||| Awaits an exact number of completed tasks without assuming submission order.
|||
collectOutcomes : Nat -> AsyncQueue -> IO (List AsyncOutcome)
collectOutcomes Z _ = pure []
collectOutcomes (S n) queue = do
  outcome <- await 10 queue (pure . Right . asyncOutcome)
  rest <- collectOutcomes n queue
  pure (outcome :: rest)

||| Checks that a submitted request completed exactly once.
|||
completed : AsyncRequestID -> AsyncTaskKind -> Nat -> List AsyncOutcome -> Bool
completed id kind count outcomes =
  length (filter (\out => out.requestID == id && out.taskKind == kind &&
                           out.taskResult == AsyncComplete && out.bytesTransferred == count) outcomes) == 1

||| Exercises budget, file IDs, copied source lifetime and close ordering.
|||
writeChecks : String -> IO ()
writeChecks path = do
  escaped <- ok !(withAsyncQueue (MkAsyncQueueLimits 3 4 1) $ \queue => do
    empty <- ok !(pollAsyncIO queue (pure . Right . asyncOutcome))
    case empty of
      Nothing => pure ()
      Just _ => die "Unexpected completion on empty async queue"
    bad !(waitAsyncIO queue 2147483648 (pure . Right . asyncOutcome))
    bad !shutdown
    bad !(openAsyncFile queue AsyncReadFile "")
    file <- ok !(openAsyncFile queue AsyncWriteFile path)
    bad !(openAsyncFile queue AsyncReadFile path)
    assert "initial size" (!(ok !(asyncFileSize file)) == 0)
    first <- ok !(withBytes 3 $ \buffer => do
      ok !(writeByte buffer FZ 0x12)
      ok !(writeByte buffer (FS FZ) 0x34)
      req <- ok !(submitAsyncWrite file 0 buffer (MkIOByteRange 0 2))
      ok !(writeByte buffer FZ 0xff)
      pure (Right req))
    second <- ok !(withBytes 2 $ \buffer => do
      ok !(writeByte buffer FZ 0x56)
      ok !(writeByte buffer (FS FZ) 0x78)
      req <- ok !(submitAsyncWrite file 2 buffer (fullIORange 2))
      bad !(submitAsyncWrite file 4 buffer (fullIORange 2))
      bad !(submitAsyncWrite file 18446744073709551615 buffer (fullIORange 2))
      bad !(submitAsyncWrite file 0 buffer (MkIOByteRange 2 1))
      pure (Right req))
    close <- ok !(submitAsyncClose file True)
    assert "unique request IDs" (first /= second && first /= close && second /= close)
    bad !(asyncFileSize file)
    bad !(submitAsyncClose file False)
    stats <- ok !(asyncQueueStats queue)
    assert "backpressure" (stats.outstanding == 3 && stats.reservedBytes == 4)
    outcomes <- collectOutcomes 3 queue
    assert "write outcomes" (completed first AsyncWrite 2 outcomes && completed second AsyncWrite 2 outcomes)
    assert "close completion" (completed close AsyncClose 0 outcomes)
    assert "file identity" (all (\out => out.fileID == Just (asyncFileID file)) outcomes)
    stats <- ok !(asyncQueueStats queue)
    assert "released budget" (stats.outstanding == 0 && stats.reservedBytes == 0)
    pure (Right (queue, file)))
  bad !(asyncQueueStats (fst escaped))
  bad !(asyncFileSize (snd escaped))

||| Checks bounded reads, scoped completion copying, receiver errors and unbounded trusted load.
|||
readChecks : String -> IO ()
readChecks path = do
  ok !(withAsyncQueue (MkAsyncQueueLimits 4 8 2) $ \queue => do
    file <- ok !(openAsyncFile queue AsyncReadFile path)
    assert "persisted length" (!(ok !(asyncFileSize file)) == 4)
    bad !(submitAsyncReadAll file 3)
    bad !(submitAsyncRead file 0 0)
    bad !(submitAsyncRead file 18446744073709551615 1)
    req <- ok !(submitAsyncReadAll file 4)
    completion <- await 10 queue $ \result => do
      let out = asyncOutcome result
      assert "read metadata" (out.requestID == req && out.taskKind == AsyncRead &&
                              out.taskResult == AsyncComplete && out.bytesRequested == 4 &&
                              out.bytesTransferred == 4)
      stats <- ok !(asyncQueueStats queue)
      assert "borrow retains budget" (stats.outstanding == 1 && stats.reservedBytes == 4)
      ok !(withBytes 4 $ \dest => do
        bad !(copyAsyncRead result 3 dest (fullIORange 4))
        bad !(copyAsyncRead result 0 dest (MkIOByteRange 3 2))
        ok !(copyAsyncRead result 0 dest (fullIORange 4))
        assert "copied first" (!(ok !(readByte dest FZ)) == 0x12)
        assert "copied last" (!(ok !(readByte dest (FS (FS (FS FZ))))) == 0x78)
        pure (Right ()))
      pure (Right result)
    ok !(withBytes 4 $ \dest => do
      bad !(copyAsyncRead completion 0 dest (fullIORange 4))
      pure (Right ()))
    assert "metadata survives" ((asyncOutcome completion).requestID == req)
    _ <- ok !(submitAsyncRead file 0 2)
    -- Receiver failure consumes and releases the completion.
    awaitFailure 10 queue
    stats <- ok !(asyncQueueStats queue)
    assert "released on failure" (stats.outstanding == 0 && stats.reservedBytes == 0)
    load <- ok !(unsafeSubmitAsyncLoadFile queue path)
    _ <- await 10 queue $ \result => do
      let out = asyncOutcome result
      assert "whole-file load" (out.requestID == load && out.taskKind == AsyncLoad &&
                               out.taskResult == AsyncComplete && out.bytesTransferred == 4 && out.fileID == Nothing)
      ok !(withBytes 2 $ \dest => do
        ok !(copyAsyncRead result 2 dest (fullIORange 2))
        assert "loaded bytes" (!(ok !(readByte dest FZ)) == 0x56)
        pure (Right ()))
      pure (Right ())
    -- Queue owns open files, including on returned failure.
    pure (Right ()))

||| Verifies returned-failure cleanup drains a pending write before the file can be reopened.
|||
cleanupChecks : String -> IO ()
cleanupChecks path = do
  bad !(withAsyncQueue {a = ()} (MkAsyncQueueLimits 1 1 1) $ \queue => do
    file <- ok !(openAsyncFile queue AsyncUpdateFile path)
    ok !(withBytes 1 $ \buffer => do
      ok !(writeByte buffer FZ 0x99)
      _ <- ok !(submitAsyncWrite file 0 buffer (fullIORange 1))
      pure (Right ()))
    pure (Left (MkSDLError "test" "intentional")))
  ok !(withAsyncQueue (MkAsyncQueueLimits 1 1 1) $ \queue => do
    file <- ok !(openAsyncFile queue AsyncReadFile path)
    _ <- ok !(submitAsyncRead file 0 1)
    _ <- await 10 queue $ \result =>
      withBytes 1 $ \dest => do
        ok !(copyAsyncRead result 0 dest (fullIORange 1))
        assert "cleanup write persisted" (!(ok !(readByte dest FZ)) == 0x99)
        pure (Right ())
    pure (Right ()))

||| Executes real asynchronous I/O against isolated fixture files.
|||
export
asyncIOChecks : IO ()
asyncIOChecks = do
  assert "valid limits" (validAsyncQueueLimits (MkAsyncQueueLimits 1 1 1))
  bad !(withAsyncQueue (MkAsyncQueueLimits 0 1 1) (\_ => pure (Right ())))
  bad !(withAsyncQueue (MkAsyncQueueLimits 1 1073741825 1) (\_ => pure (Right ())))
  pid <- getPID
  stamp <- time
  let root = "sdl3-async-test-" ++ show pid ++ "-" ++ show stamp
  Right () <- createDir root | Left err => die (show err)
  let path = root ++ "/async.bin"
  writeChecks path
  readChecks path
  cleanupChecks path
  ok !(removePath path)
  ok !(removePath root)
