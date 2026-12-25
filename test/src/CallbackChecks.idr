module CallbackChecks

import Data.List
import SDL3
import System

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
bad (Right _) = die "Expected callback failure"

||| Checks a notification test assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: callback " ++ label)

||| Checks that the observed event notification preserves its exact native type.
|||
observedCode : CallbackNotice WatchEvents -> EventTypeCode
observedCode (ObservedEvent notice) = notice.eventType

||| Exercises independent bounded watches, overflow, filtering and cleanup.
|||
eventCallbackChecks : IO ()
eventCallbackChecks = do
  ok !(withSDL [Events] $ do
    event <- ok !registerUserEvent
    let code = registeredEventCode event
    ok !(flushEvents AllEvents)
    bad !(withEventWatch 0 (\_ => pure (Right ())))
    bad !(withEventWatch 4097 (\_ => pure (Right ())))
    escaped <- ok !(withEventWatch 2 $ \watch => do
      bad !shutdown
      empty <- ok !(pollCallback watch)
      case empty of
        Nothing => pure ()
        Just _ => die "Unexpected initial watch notification"
      ok !(withEventWatch 4 $ \other => do
        _ <- ok !(pushUserEvent event Nothing 1)
        _ <- ok !(pushUserEvent event Nothing 2)
        _ <- ok !(pushUserEvent event Nothing 3)
        stats <- ok !(getCallbackStats watch)
        assert "bounded queue" (stats.capacity == 2 && stats.pending == 2 && stats.overflowDrops == 1)
        notices <- ok !(drainCallbacks 2 watch)
        assert "watch codes" (map observedCode notices == [code, code])
        otherNotices <- ok !(drainCallbacks 4 other)
        assert "independent watch" (map observedCode otherNotices == [code, code, code])
        assert "events not consumed" (!(ok !(countEvents (OnlyEvent code))) == 3)
        pure (Right ()))
      ok !(flushEvents AllEvents)
      ok !(withEventFilter (DropEventType code) $ do
        bad !(withEventFilter (AllowEventType code) (pure (Right ())))
        result <- ok !(pushUserEvent event Nothing 7)
        case result of
          Filtered => pure ()
          Queued => die "Event filter did not drop event"
        assert "filtered event absent" (!(ok !(countEvents (OnlyEvent code))) == 0)
        pure (Right ()))
      other <- ok !registerUserEvent
      ok !(withEventFilter (AllowEventType code) $ do
        result <- ok !(pushUserEvent other Nothing 7)
        case result of
          Filtered => pure ()
          Queued => die "Event allow policy did not filter"
        _ <- ok !(pushUserEvent event Nothing 8)
        pure (Right ()))
      ok !(flushEvents AllEvents)
      _ <- ok !(drainCallbacks 10 watch)
      _ <- ok !(pushUserEvent event Nothing 9)
      _ <- ok !(pushUserEvent event Nothing 10)
      failed <- dispatchCallbacks 2 watch (\_ => pure (Left (MkSDLError "test" "intentional handler failure")))
      case failed of
        Left err => assert "handler error" (err.operation == "test")
        Right _ => die "Expected handler failure"
      stats <- ok !(getCallbackStats watch)
      assert "dispatch stops after error" (stats.pending == 1)
      dispatched <- ok !(dispatchCallbacks 1 watch (\_ => pure (Right ())))
      assert "bounded dispatch" (dispatched == 1)
      pure (Right watch))
    bad !(pollCallback escaped)
    bad !(getCallbackStats escaped)
    ok !(flushEvents AllEvents)
    _ <- ok !(pushUserEvent event Nothing 11)
    ok !(flushEvents AllEvents)
    pure (Right ()))

||| Validates copied log messages, overflow-independent truncation and scoped capture.
|||
logCallbackChecks : IO ()
logCallbackChecks = do
  old <- getLogPriority 0
  escaped <- ok !(withLogCapture 4 $ \logs => do
    bad !(withLogCapture 1 (\_ => pure (Right ())))
    -- Critical exceeds normal application thresholds.
    logMessage 0 Critical "café literal %s"
    logMessage 0 Critical (pack (replicate 510 'x') ++ "é" ++ "tail")
    notices <- ok !(drainCallbacks 4 logs)
    case notices of
      [CapturedLog first, CapturedLog second] => do
        assert "log copy" (first.message == "café literal %s" && first.category == 0 && not first.truncated)
        assert "UTF-8 truncation boundary" (second.truncated && second.message == pack (replicate 510 'x'))
      _ => die "Expected two retained log notifications"
    pure (Right logs))
  bad !(pollCallback escaped)
  assert "priority unchanged" (!(getLogPriority 0) == old)
  bad !(withLogCapture {a = ()} 1 (\_ => pure (Left (MkSDLError "test" "intentional"))))
  ok !(withLogCapture 1 (\_ => pure (Right ())))

||| Uses an unbound silent PCM stream, so no sound device is needed.
|||
audioCallbackChecks : IO ()
audioCallbackChecks = do
  format <- audioFormat PCM_S16LE
  let spec = MkAudioSpec format 1 8000
  ok !(withAudioStream spec spec $ \stream => do
    escaped <- ok !(withAudioGetNotifications stream 4 $ \gets =>
      withAudioPutNotifications stream 4 $ \puts => do
        bad !(withAudioGetNotifications stream 1 (\_ => pure (Right ())))
        bad !(withAudioPutNotifications stream 1 (\_ => pure (Right ())))
        ok !(withBytes 8 $ \src => withBytes 8 $ \dst => do
          _ <- ok !(getAudioData stream dst 8)
          ok !(putAudioData stream src 8)
          _ <- ok !(getAudioData stream dst 8)
          putNotices <- ok !(drainCallbacks 4 puts)
          getNotices <- ok !(drainCallbacks 4 gets)
          assert "put notifications" (not (null putNotices))
          assert "get notifications" (not (null getNotices))
          pure (Right ()))
        pure (Right gets))
    bad !(pollCallback escaped)
    ok !(withAudioGetNotifications stream 2 (\_ => pure (Right ())))
    pure (Right ()))

||| Executes the retained native callback integration checks.
|||
export
callbackChecks : IO ()
callbackChecks = do
  eventCallbackChecks
  logCallbackChecks
  audioCallbackChecks
  _ <- callbackContentionDrops
  pure ()
