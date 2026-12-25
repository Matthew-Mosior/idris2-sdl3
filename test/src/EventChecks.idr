module EventChecks

import SDL3
import System

%default covering

||| Checks a boolean assertion.
|||
check : String -> Bool -> IO ()
check label True = pure ()
check label False = die ("FAILED: " ++ label)

||| Extracts a successful result.
|||
ok : Either SDLError a -> IO a
ok (Left err) = die (show err)
ok (Right value) = pure value

||| Requires a successful enqueue.
|||
queued : Either SDLError PushResult -> IO ()
queued result = case ! (ok result) of
  Queued => pure ()
  Filtered => die "Unexpected event filter"

||| Requires an event and validates its exact code and signed payload.
|||
user : EventTypeCode -> Int32 -> Maybe WindowID -> Maybe Event -> IO ()
user expected value window Nothing = die "Missing user event"
user expected value window (Just event) = do
  check "user type" (event.eventType == expected && event.kind == UserKind)
  case event.payload of
    UserData data' => do
      check "user code" (data'.code == value)
      check "user window" (data'.window == window)
      check "user pointer flags" (not data'.hasData1 && not data'.hasData2)
    _ => die "Incorrect user event payload"

||| Tests queue manipulation, bounded dispatch and loop termination.
|||
queueChecks : IO (Either SDLError ())
queueChecks = do
  first <- ok !registerUserEvent
  second <- ok !registerUserEvent
  let a = registeredEventCode first
  let b = registeredEventCode second
  check "registered codes unique" (a /= b)
  let range = BetweenEvents a b
  ok !(flushEvents AllEvents)
  ok !(setEventEnabled a False)
  check "disabled" (not !(ok !(eventEnabled a)))
  ok !(setEventEnabled a True)
  check "enabled" !(ok !(eventEnabled a))
  queued !(pushUserEvent first (Just (MkWindowID 7)) (-42))
  queued !(pushUserEvent second Nothing 91)
  check "count" (!(ok !(countEvents range)) == 2)
  check "has" !(ok !(hasEvents range))
  user a (-42) (Just (MkWindowID 7)) !(ok !(peekEvent range))
  check "peek nondestructive" (!(ok !(countEvents range)) == 2)
  user b 91 Nothing !(ok !(getQueuedEvent (OnlyEvent b)))
  user a (-42) (Just (MkWindowID 7)) !(ok !(getQueuedEvent range))
  check "empty range" (not !(ok !(hasEvents range)))
  queued !(pushUserEvent first Nothing 1)
  queued !(pushUserEvent second Nothing 2)
  ok !(flushEvents (OnlyEvent a))
  check "selective flush" (!(ok !(countEvents range)) == 1)
  user b 2 Nothing !(ok !(getQueuedEvent range))
  ok !(flushEvents AllEvents)
  queued !(pushUserEvent first Nothing 3)
  user a 3 Nothing (Just !(ok !waitEvent))
  queued !(pushUserEvent first Nothing 4)
  user a 4 Nothing !(ok !(waitEventTimeout 100))
  ok !(flushEvents AllEvents)
  case !(ok !(waitEventTimeout 0)) of
    Nothing => pure ()
    Just _ => die "Expected empty timed wait"
  case !(waitEventTimeout 2147483648) of
    Left _ => pure ()
    Right _ => die "Expected overflow rejection"
  queued !(pushUserEvent first Nothing 5)
  queued !(pushUserEvent second Nothing 6)
  case !(dispatchEvents 2 (\event => do
    user a 5 Nothing (Just event)
    pure (Left (MkSDLError "test" "intentional")))) of
    Left (MkSDLError "test" "intentional") => pure ()
    Left err => die ("Unexpected dispatch error: " ++ show err)
    Right _ => die "Expected dispatch failure"
  user b 6 Nothing !(ok !(getQueuedEvent range))
  check "dispatch range empty" (!(ok !(countEvents range)) == 0)
  -- The early dispatch failure leaves SDL's poll cycle unfinished.
  -- Peeping the last user event does not consume its poll sentinel.
  -- Finish that cycle before enqueuing events for the next test.
  case !(ok !pollEvent) of
    Nothing => pure ()
    Just _ => die "Unexpected event at the end of the dispatch cycle"
  queued !(pushUserEvent first Nothing 7)
  queued !(pushUserEvent second Nothing 8)
  queued !(pushUserEvent first Nothing 9)
  case !(ok !(pollEvents 0)) of
    [] => pure ()
    _ => die "Incorrect zero-bound poll"
  check "zero-bound poll preserves queue" (!(ok !(countEvents range)) == 3)
  case !(ok !(pollEvents 2)) of
    [x, y] => do
      user a 7 Nothing (Just x)
      user b 8 Nothing (Just y)
    events => die ("Incorrect bounded poll: expected 2 events, got " ++ show (length events))
  check "bounded poll preserves remaining event" (!(ok !(countEvents range)) == 1)
  user a 9 Nothing !(ok !pollEvent)
  case !(ok !pollEvent) of
    Nothing => pure ()
    Just _ => die "Unexpected event at the end of the bounded poll cycle"
  queued !pushQuitEvent
  result <- ok !(runEventLoop () (\_, event =>
    pure (Right (if event.kind == QuitRequested then Stop True else Continue ()))))
  check "loop stopped" result
  pure (Right ())

||| Tests event-subsystem checks and scoped event processing.
|||
export
eventChecks : IO ()
eventChecks = do
  case !pollEvent of
    Left _ => pure ()
    Right _ => die "Expected uninitialized events failure"
  ok !(withSDL [Events] queueChecks)
