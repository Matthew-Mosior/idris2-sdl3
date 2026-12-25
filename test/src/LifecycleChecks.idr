module LifecycleChecks

import Data.IORef
import SDL3
import System

%default covering

||| Extracts a successful result or fails the test.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Requires a structured SDL failure.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected lifecycle or platform error"

||| Checks an integration assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: lifecycle " ++ label)

||| Checks pure lifecycle classification and absorbing termination state.
|||
phaseChecks : IO ()
phaseChecks = do
  assert "will background" (advanceApplicationPhase AppForeground AppWillBackground == AppSuspending)
  assert "did background" (advanceApplicationPhase AppForeground AppDidBackground == AppBackground)
  assert "will foreground" (advanceApplicationPhase AppBackground AppWillForeground == AppResuming)
  assert "did foreground" (advanceApplicationPhase AppBackground AppDidForeground == AppForeground)
  assert "duplicate" (advanceApplicationPhase AppBackground AppDidBackground == AppBackground)
  assert "memory warning unchanged" (advanceApplicationPhase AppBackground AppLowMemory == AppBackground)
  assert "termination absorbing" (advanceApplicationPhase AppEnding AppDidForeground == AppEnding)
  code <- eventKindCode DidEnterBackground
  case code of
    Nothing => die "No lifecycle event code"
    Just native => do
      let sample = MkEvent native 123 DidEnterBackground NoEventData
      case lifecycleFromEvent sample of
        Just (MkLifecycleNotice AppDidBackground 123) => pure ()
        _ => die "Incorrect lifecycle classification"
      notice <- lifecycleFromNotice (MkEventNotice native 456)
      case notice of
        Just (MkLifecycleNotice AppDidBackground 456) => pure ()
        _ => die "Incorrect event watch lifecycle classification"
  case classifyLifecycle KeyDown of
    Nothing => pure ()
    Just _ => die "Classified ordinary event as lifecycle"

||| Confirms bounded event processing, quit delivery and one cleanup invocation.
|||
quitChecks : IO ()
quitChecks = do
  cleaned <- newIORef (the Nat 0)
  let hooks : AppCallbacks Nat = MkAppCallbacks
        (do
          ok !(flushEvents AllEvents)
          event <- ok !registerUserEvent
          _ <- ok !(pushUserEvent event Nothing 1)
          _ <- ok !pushQuitEvent
          _ <- ok !(pushUserEvent event Nothing 2)
          pure (Right 0))
        (\context, value, event => do
          assert "foreground" (context.phase == AppForeground)
          case event.kind of
            UserKind => pure (Right (ContinueApp (S value)))
            QuitRequested => pure (Right (ContinueApp (S value)))
            _ => pure (Right (ContinueApp value)))
        (\_, value => pure (Right (ContinueApp value)))
        (\context, value, reason => do
          assert "quit delivered" (value == 2)
          assert "bounded event processing" (context.completedFrames >= 1)
          assert "quit exit reason" (case reason of AppQuitEvent => True; _ => False)
          assert "later events retained" (!(ok !(countEvents AllEvents)) >= 1)
          modifyIORef cleaned S
          bad !shutdown
          pure (the (Either SDLError ()) (Right ())))
  reason <- ok !(runApplication (MkAppLoopConfig 1 0 (Just 20) StopOnQuit) [] hooks)
  case reason of
    AppQuitEvent => pure ()
    _ => die "Expected quit exit"
  assert "one cleanup" (!(readIORef cleaned) == 1)

||| Checks a delivered quit that does not stop the loop and a returned event failure.
|||
eventPolicyChecks : IO ()
eventPolicyChecks = do
  let deliver : AppCallbacks Nat = MkAppCallbacks
        (do ok !(flushEvents AllEvents)
            _ <- ok !pushQuitEvent
            pure (Right 0))
        (\_, value, event => case event.kind of
          QuitRequested => pure (Right (ContinueApp (S value)))
          _ => pure (Right (ContinueApp value)))
        (\_, value => pure (Right (if value == 1 then FinishApp value else ContinueApp value)))
        (\context, value, reason => do
          assert "quit policy delivers without stopping" (value == 1 && context.completedFrames >= 1)
          assert "quit policy explicit stop" (case reason of AppFinished => True; _ => False)
          pure (the (Either SDLError ()) (Right ())))
  _ <- ok !(runApplication (MkAppLoopConfig 16 0 (Just 20) DeliverQuit) [] deliver)
  let failed : AppCallbacks Nat = MkAppCallbacks
        (do ok !(flushEvents AllEvents)
            kind <- ok !registerUserEvent
            _ <- ok !(pushUserEvent kind Nothing 1)
            pure (Right 7))
        (\_, value, event => case event.kind of
          UserKind => pure (Left (MkSDLError "event" "intentional"))
          _ => pure (Right (ContinueApp value)))
        (\_, value => pure (Right (ContinueApp value)))
        (\_, value, reason => do
          assert "event failure retains last state" (value == 7)
          assert "event failure reason" (case reason of AppFailed err => err.operation == "event"; _ => False)
          pure (the (Either SDLError ()) (Right ())))
  result <- runApplication (MkAppLoopConfig 16 0 (Just 20) StopOnQuit) [] failed
  case result of
    Left err => assert "event failure propagated" (err.operation == "event")
    Right _ => die "Event failure lost"

||| Checks frame limits, explicit stop, nested runner rejection and init/event/iterate failures.
|||
failureChecks : IO ()
failureChecks = do
  calls <- newIORef (the Nat 0)
  let quiet : AppCallbacks Nat = MkAppCallbacks
        (pure (Right 0))
        (\_, n, _ => pure (Right (ContinueApp n)))
        (\_, n => pure (Right (ContinueApp (S n))))
        (\_, _, _ => pure (the (Either SDLError ()) (Right ())))
  let capped : AppCallbacks Nat = MkAppCallbacks
        (do
          bad !(runApplication defaultAppLoopConfig [] quiet)
          ok !(flushEvents AllEvents)
          pure (Right 0))
        (\_, n, _ => pure (Right (ContinueApp n)))
        (\_, n => pure (Right (ContinueApp (S n))))
        (\context, n, reason => do
          assert "capped frame count" (context.completedFrames == 3 && n == 3)
          assert "frame-limit exit reason" (case reason of AppFrameLimit => True; _ => False)
          modifyIORef calls S
          pure (the (Either SDLError ()) (Right ())))
  _ <- ok !(runApplication (MkAppLoopConfig 2 0 (Just 3) StopOnQuit) [] capped)
  let failedInit : AppCallbacks Nat = MkAppCallbacks
        (pure (Left (MkSDLError "init" "intentional")))
        (\_, n, _ => pure (Right (ContinueApp n)))
        (\_, n => pure (Right (ContinueApp n)))
        (\_, _, _ => die "Cleanup called after unsuccessful init")
  bad !(runApplication defaultAppLoopConfig [] failedInit)
  let failedFrame : AppCallbacks Nat = MkAppCallbacks
        (do ok !(flushEvents AllEvents)
            pure (Right 42))
        (\_, n, _ => pure (Right (ContinueApp n)))
        (\_, _ => pure (Left (MkSDLError "iterate" "intentional")))
        (\context, n, reason => do
          assert "last good state" (context.completedFrames == 0 && n == 42)
          assert "failure reason" (case reason of AppFailed err => err.operation == "iterate"; _ => False)
          modifyIORef calls S
          pure (Left (MkSDLError "cleanup" "secondary failure")))
  result <- runApplication (MkAppLoopConfig 1 0 (Just 2) StopOnQuit) [] failedFrame
  case result of
    Left err => assert "primary failure" (err.operation == "iterate")
    Right _ => die "Iteration failure lost"
  let finished : AppCallbacks Nat = MkAppCallbacks
        (do ok !(flushEvents AllEvents)
            pure (Right 0))
        (\_, n, _ => pure (Right (ContinueApp n)))
        (\_, n => pure (Right (FinishApp (S n))))
        (\context, n, reason => do
          assert "explicit stop" (n == 1 && context.completedFrames == 1)
          assert "explicit exit reason" (case reason of AppFinished => True; _ => False)
          modifyIORef calls S
          pure (the (Either SDLError ()) (Right ())))
  _ <- ok !(runApplication (MkAppLoopConfig 1 0 (Just 2) StopOnQuit) [] finished)
  assert "cleared loop guard" (!(readIORef calls) == 3)
  bad !(runApplication (MkAppLoopConfig 0 0 (Just 1) StopOnQuit) [] quiet)

||| Exercises portable platform queries without modifying the user's clipboard or launching dialogs.
|||
platformChecks : IO ()
platformChecks = do
  name <- ok !getPlatformName
  assert "platform name" (name /= "")
  _ <- getSandbox
  _ <- getDeviceFormFactor
  cpu <- getCPUInfo
  assert "SIMD alignment" (cpu.simdAlignmentBytes > 0)
  case cpu.logicalCores of
    Nothing => pure ()
    Just n => assert "CPU count" (n > 0)
  power <- getPowerInfo
  case power of
    Left err => putStrLn ("SKIP: power information unavailable: " ++ show err)
    Right info => case info.batteryPercent of
      Nothing => pure ()
      Just n => assert "battery percent" (n <= 100)
  locales <- getPreferredLocales
  case locales of
    Left err => putStrLn ("SKIP: preferred locales unavailable: " ++ show err)
    Right entries => do
      assert "locale count bounded" (length entries <= 256)
      assert "language strings" (all (\entry => entry.language /= "") entries)
      if null entries then pure () else bad !(getPreferredLocalesWithin 0)
  bad !(getPreferredLocalesWithin 4097)
  previous <- ok !(getApplicationMetadata AppCreator)
  ok !(setApplicationMetadata AppCreator (Just "Idris2 SDL3 test café"))
  assert "metadata copied" (!(ok !(getApplicationMetadata AppCreator)) == Just "Idris2 SDL3 test café")
  ok !(setApplicationMetadata AppCreator Nothing)
  assert "metadata cleared" (!(ok !(getApplicationMetadata AppCreator)) == Nothing)
  ok !(setApplicationMetadata AppCreator previous)
  bad !(setApplicationMetadata AppCreator (Just "bad\0value"))
  bad !(openURL "")
  bad !(openURL "bad\0url")
  bad !(setClipboardText SystemClipboard "bad\0text")
  bad !(showSimpleMessageBox MessageInformation "bad\0title" "" Nothing)
  supported <- androidSupported
  if supported then pure ()
     else do
       bad !getAndroidSDKVersion
       bad !(getAndroidPath AndroidInternal)
       bad !getAndroidStorageAccess

||| Executes desktop lifecycle and platform integration checks.
|||
export
lifecycleChecks : IO ()
lifecycleChecks = do
  phaseChecks
  quitChecks
  eventPolicyChecks
  failureChecks
  platformChecks
