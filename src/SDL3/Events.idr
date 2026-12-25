module SDL3.Events

import Data.Bits
import SDL3.App
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Window
import SDL3.Internal.Video
import public SDL3.Events.Types

%default total

||| A registered native application event type. Registration lasts for the SDL session.
|||
export
data RegisteredEvent : Type where
  MkRegisteredEvent : EventTypeCode -> RegisteredEvent

||| Extracts a registered event's exact native code for queue selection.
|||
export
registeredEventCode : RegisteredEvent -> EventTypeCode
registeredEventCode (MkRegisteredEvent code) = code

||| Checks the main thread and the SDL event subsystem before every queue operation.
|||
export
withEventsCheck : String -> IO (Either SDLError a) -> IO (Either SDLError a)
withEventsCheck op action = do
  main <- requireMainThread op
  case main of
    Left err => pure (Left err)
    Right () => do
      flags <- initialized [SDL3.Init.Events]
      if flags == 0 then pure (Left (MkSDLError op "SDL event subsystem is not initialized"))
         else action

||| Resolves a supported event kind into the native SDL event type.
||| UserKind and UnknownKind do not have a single exact native code.
|||
export
eventKindCode : EventKind -> IO (Maybe EventTypeCode)
eventKindCode kind = do
  code <- primIO (prim__eventKindCode (eventKindTag kind))
  pure (if code == 0 then Nothing else Just (MkEventTypeCode code))

||| Resolves and validates an inclusive native event selection.
|||
private
selectionBounds : EventSelection -> IO (Either SDLError (Bits32, Bits32))
selectionBounds selection = do
  low <- primIO prim__eventFirst
  high <- primIO prim__eventLast
  let bounds : (Bits32, Bits32) = case selection of
                     AllEvents => (low, high)
                     OnlyEvent (MkEventTypeCode code) => (code, code)
                     BetweenEvents (MkEventTypeCode lo) (MkEventTypeCode hi) => (lo, hi)
  let (from, to) = bounds
  if from > to || from < low || to > high
     then pure (Left (MkSDLError "event selection" "Invalid native event range"))
     else pure (Right (from, to))

||| Validates a selection and passes its native bounds to a synchronous operation.
|||
private
withSelection : EventSelection -> (Bits32 -> Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSelection selection action = do
  bounds <- selectionBounds selection
  case bounds of
    Left err => pure (Left err)
    Right (lo, hi) => action lo hi

||| Reads one normalized integer field from an owned event snapshot.
|||
private
u : Cast Bits64 a => AnyPtr -> Bits32 -> IO a
u ptr index = cast <$> primIO (prim__eventSnapshotInt ptr index)

||| Reads one boolean field from an owned event snapshot.
|||
private
b : AnyPtr -> Bits32 -> IO Bool
b ptr index = (/= 0) <$> primIO (prim__eventSnapshotInt ptr index)

||| Reads one floating field.
|||
private
f : AnyPtr -> Bits32 -> IO Double
f ptr index = primIO (prim__eventSnapshotFloat ptr index)

||| Reads a pair of subpixel coordinates.
|||
private
fp : AnyPtr -> Bits32 -> IO FPoint
fp ptr index = MkFPoint <$> f ptr index <*> f ptr (index + 1)

||| Reads a window identifier with SDL's zero sentinel represented by Nothing.
|||
private
win : AnyPtr -> IO (Maybe WindowID)
win ptr = do
  code <- the (IO Bits32) (u ptr 0)
  pure (if code == 0 then Nothing else Just (MkWindowID code))

||| Copies a borrowed string while the owned native snapshot remains live.
|||
private
borrowedString : Ptr String -> Maybe String
borrowedString ptr = if prim__nullPtr ptr /= 0 then Nothing else Just (prim__getString ptr)

||| Reads an optional string field from the snapshot.
|||
private
txt : AnyPtr -> Bits32 -> IO (Maybe String)
txt ptr index = borrowedString <$> primIO (prim__eventSnapshotText ptr index)

||| Copies the validated native list of event strings before snapshot destruction.
|||
private
texts : AnyPtr -> IO (List String)
texts ptr = do
  count <- primIO (prim__eventSnapshotListCount ptr)
  collect (cast count) 0 $ \index => do
    value <- primIO (prim__eventSnapshotListText ptr index)
    pure (maybe "" id (borrowedString value))

||| Reads a signed two-coordinate integer pair.
|||
private
ip : AnyPtr -> Bits32 -> IO Point
ip ptr index = MkPoint <$> u ptr index <*> u ptr (index + 1)

||| Decodes an event snapshot's typed payload. Family tags are assigned in the C manifest.
|||
private
decodePayload : AnyPtr -> EventKind -> Bits32 -> IO EventPayload
decodePayload p _ 1 = UserData <$> (MkUserEvent <$> win p <*> u p 1 <*> b p 2 <*> b p 3)
decodePayload _ _ 2 = pure NoEventData
decodePayload p _ 3 = DisplayData <$> (MkDisplayID <$> u p 0) <*> u p 1 <*> u p 2
decodePayload p _ 4 = WindowData <$> (MkWindowID <$> u p 0) <*> u p 1 <*> u p 2
decodePayload p _ 5 = KeyData <$> (MkKeyboardEvent <$> win p <*> (MkKeyboardID <$> u p 1)
                         <*> (MkScancode <$> u p 2) <*> (MkKeycode <$> u p 3)
                         <*> (MkKeyModifiers <$> u p 4) <*> u p 5 <*> b p 6 <*> b p 7)
decodePayload p _ 6 = TextInputData <$> win p <*> txt p 0
decodePayload p _ 7 = TextEditingData <$> win p <*> u p 1 <*> u p 2 <*> txt p 0
decodePayload p _ 8 = TextCandidatesData <$> win p <*> u p 1 <*> b p 2 <*> texts p
decodePayload p _ 9 = MouseMotionData <$> (MkMouseMotionEvent <$> win p <*> (MkMouseID <$> u p 1)
                          <*> u p 2 <*> fp p 0 <*> fp p 2)
decodePayload p _ 10 = MouseButtonData <$> (MkMouseButtonEvent <$> win p <*> (MkMouseID <$> u p 1)
                           <*> u p 2 <*> b p 3 <*> u p 4 <*> fp p 0)
decodePayload p _ 11 = MouseWheelData <$> (MkMouseWheelEvent <$> win p <*> (MkMouseID <$> u p 1)
                           <*> u p 2 <*> fp p 0 <*> fp p 2 <*> ip p 3)
decodePayload p _ 12 = KeyboardDeviceData . MkKeyboardID <$> u p 0
decodePayload p _ 13 = MouseDeviceData . MkMouseID <$> u p 0
decodePayload p _ 14 = JoystickDeviceData . MkJoystickID <$> u p 0
decodePayload p _ 15 = JoystickAxisData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> u p 2
decodePayload p _ 16 = JoystickBallData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> u p 2 <*> u p 3
decodePayload p _ 17 = JoystickHatData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> u p 2
decodePayload p _ 18 = JoystickButtonData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> b p 2
decodePayload p _ 19 = JoystickBatteryData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> u p 2
decodePayload p _ 20 = GamepadDeviceData . MkJoystickID <$> u p 0
decodePayload p _ 21 = GamepadAxisData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> u p 2
decodePayload p _ 22 = GamepadButtonData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> b p 2
decodePayload p _ 23 = GamepadTouchpadData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> u p 2
                         <*> fp p 0 <*> f p 2
decodePayload p _ 24 = GamepadSensorData <$> (MkJoystickID <$> u p 0) <*> u p 1 <*> u p 2
                         <*> collect 3 0 (f p)
decodePayload p _ 25 = FingerData <$> win p <*> (MkTouchID <$> u p 1) <*> (MkFingerID <$> u p 2)
                         <*> fp p 0 <*> fp p 2 <*> f p 4
decodePayload p _ 26 = ClipboardData <$> b p 0 <*> texts p
decodePayload p DropBegin 27 = DropData <$> win p <*> pure Nothing <*> txt p 0 <*> txt p 1
decodePayload p _ 27 = DropData <$> win p <*> (Just <$> fp p 0) <*> txt p 0 <*> txt p 1
decodePayload p _ 28 = AudioDeviceData <$> (MkAudioDeviceID <$> u p 0) <*> b p 1
decodePayload p _ 29 = SensorData <$> (MkSensorID <$> u p 0) <*> u p 1 <*> collect 6 0 (f p)
decodePayload p _ 30 = CameraDeviceData . MkCameraDeviceID <$> u p 0
decodePayload p _ 31 = RenderData . MkWindowID <$> u p 0
decodePayload p _ 32 = PenProximityData <$> win p <*> (MkPenID <$> u p 1)
decodePayload p _ 33 = PenTouchData <$> win p <*> (MkPenID <$> u p 1) <*> u p 2 <*> b p 3 <*> b p 4 <*> fp p 0
decodePayload p _ 34 = PenButtonData <$> win p <*> (MkPenID <$> u p 1) <*> u p 2 <*> u p 3 <*> b p 4 <*> fp p 0
decodePayload p _ 35 = PenMotionData <$> win p <*> (MkPenID <$> u p 1) <*> u p 2 <*> fp p 0
decodePayload p _ 36 = PenAxisData <$> win p <*> (MkPenID <$> u p 1) <*> u p 2 <*> u p 3 <*> fp p 0 <*> f p 2
decodePayload p _ 37 = PinchData <$> win p <*> f p 0
decodePayload _ _ 38 = pure NoEventData
decodePayload _ _ _ = pure UnknownData

||| Decodes and releases an immutable native snapshot without retaining native pointers.
|||
private
retrieve : String -> Bits32 -> Int64 -> EventSelection -> IO (Either SDLError (Maybe Event))
retrieve op mode timeout selection = withEventsCheck op $
  withSelection selection $ \lo, hi => do
    ptr <- primIO (prim__retrieveEvent mode timeout lo hi)
    null <- primIO (prim__isNull ptr)
    if null /= 0 then Left <$> failure op
       else do
         status <- primIO (prim__eventSnapshotStatus ptr)
         result <- if status == 0 then pure Nothing
                   else do
                     code <- primIO (prim__eventSnapshotType ptr)
                     timestamp <- primIO (prim__eventSnapshotTimestamp ptr)
                     tag <- primIO (prim__eventSnapshotTag ptr)
                     family <- primIO (prim__eventSnapshotFamily ptr)
                     let kind = decodeEventKind tag
                     payload <- decodePayload ptr kind family
                     pure (Just (MkEvent (MkEventTypeCode code) timestamp kind payload))
         primIO (prim__destroyEventSnapshot ptr)
         pure (Right result)

||| Pumps native events without removing queued events.
|||
export
pumpEvents : IO (Either SDLError ())
pumpEvents = withEventsCheck "SDL_PumpEvents" $ do
  primIO prim__pumpEvents
  pure (Right ())

||| Polls and removes one event, implicitly pumping when SDL requires it.
||| Nothing can mark the end of a poll cycle even if newer events are queued.
|||
export
pollEvent : IO (Either SDLError (Maybe Event))
pollEvent = retrieve "SDL_PollEvent" 0 0 AllEvents

||| Blocks until the next event is removed, or returns a native error.
|||
export
waitEvent : IO (Either SDLError Event)
waitEvent = do
  result <- retrieve "SDL_WaitEvent" 1 0 AllEvents
  case result of
    Left err => pure (Left err)
    Right (Just event) => pure (Right event)
    Right Nothing => pure (Left (MkSDLError "SDL_WaitEvent" "No event returned"))

||| Waits for at most the given number of milliseconds. Nothing represents timeout.
||| SDL does not guarantee exact wait duration.
|||
export
waitEventTimeout : Nat -> IO (Either SDLError (Maybe Event))
waitEventTimeout ms =
  if ms > 2147483647 then pure (Left (MkSDLError "SDL_WaitEventTimeout" "Timeout exceeds Sint32"))
     else retrieve "SDL_WaitEventTimeout" 2 (cast ms) AllEvents

||| Peeks at the first matching queued event without removing it or pumping.
|||
export
peekEvent : EventSelection -> IO (Either SDLError (Maybe Event))
peekEvent = retrieve "SDL_PeepEvents (peek)" 3 0

||| Removes the first matching queued event without pumping.
|||
export
getQueuedEvent : EventSelection -> IO (Either SDLError (Maybe Event))
getQueuedEvent = retrieve "SDL_PeepEvents (get)" 4 0

||| Counts matching queued events without pumping.
|||
export
countEvents : EventSelection -> IO (Either SDLError Nat)
countEvents selection = withEventsCheck "SDL_PeepEvents (count)" $
  withSelection selection $ \lo, hi => do
    count <- primIO (prim__countEvents lo hi)
    if count < 0 then Left <$> failure "SDL_PeepEvents" else pure (Right (cast count))

||| Checks whether matching events are pending without pumping.
|||
export
hasEvents : EventSelection -> IO (Either SDLError Bool)
hasEvents selection = withEventsCheck "SDL_HasEvents" $
  withSelection selection $ \lo, hi => Right . (/= 0) <$> primIO (prim__hasEvents lo hi)

||| Removes all matching queued events. This is destructive and does not pump.
|||
export
flushEvents : EventSelection -> IO (Either SDLError ())
flushEvents selection = withEventsCheck "SDL_FlushEvents" $
  withSelection selection $ \lo, hi => do
    primIO (prim__flushEvents lo hi)
    pure (Right ())

||| Sets event generation state for exactly one native event type.
|||
export
setEventEnabled : EventTypeCode -> Bool -> IO (Either SDLError ())
setEventEnabled code@(MkEventTypeCode native) enabled = withEventsCheck "SDL_SetEventEnabled" $
  withSelection (OnlyEvent code) $ \_, _ => do
    primIO (prim__setEventEnabled native (if enabled then 1 else 0))
    pure (Right ())

||| Queries event generation state for one native event type.
|||
export
eventEnabled : EventTypeCode -> IO (Either SDLError Bool)
eventEnabled code@(MkEventTypeCode native) = withEventsCheck "SDL_EventEnabled" $
  withSelection (OnlyEvent code) $ \_, _ => Right . (/= 0) <$> primIO (prim__eventEnabled native)

||| Allocates one unique application event type from the current SDL session.
|||
export
registerUserEvent : IO (Either SDLError RegisteredEvent)
registerUserEvent = withEventsCheck "SDL_RegisterEvents" $ do
  code <- primIO prim__registerUserEvent
  if code == 0 then Left <$> failure "SDL_RegisterEvents"
     else pure (Right (MkRegisteredEvent (MkEventTypeCode code)))

||| Clears stale errors before pushing, distinguishing filtering from reported failure.
|||
private
push : String -> PrimIO Bits32 -> IO (Either SDLError PushResult)
push op action = withEventsCheck op $ do
  clearError
  result <- primIO action
  if result /= 0 then pure (Right Queued)
     else do
       message <- getError
       if message == "" then pure (Right Filtered) else pure (Left (MkSDLError op message))

||| Pushes a registered user event containing a signed integer and optional window ID.
||| Native pointer payloads are always null.
|||
export
pushUserEvent : RegisteredEvent -> Maybe WindowID -> Int32 -> IO (Either SDLError PushResult)
pushUserEvent (MkRegisteredEvent (MkEventTypeCode code)) window value =
  let id : Bits32 = case window of
             Nothing => 0
             Just (MkWindowID wid) => wid
   in push "SDL_PushEvent" (prim__pushUserEvent code id (cast value))

||| Pushes a synthetic quit request through SDL's event filter.
|||
export
pushQuitEvent : IO (Either SDLError PushResult)
pushQuitEvent = push "SDL_PushEvent (quit)" prim__pushQuitEvent

||| Polls up to a bounded number of events in queue order.
||| Stops at the end of the current native polling cycle.
||| A later error may occur after earlier events have already been removed.
|||
export
pollEvents : Nat -> IO (Either SDLError (List Event))
pollEvents Z = pure (Right [])
pollEvents (S n) = do
  next <- pollEvent
  case next of
    Left err => pure (Left err)
    Right Nothing => pure (Right [])
    Right (Just event) => do
      rest <- pollEvents n
      pure (map (event ::) rest)

||| Dispatches up to a bounded number of events to an Idris handler.
||| Stops at the end of the current native polling cycle.
||| Stops at the first returned error without consuming further events.
|||
export
dispatchEvents : Nat -> (Event -> IO (Either SDLError ())) -> IO (Either SDLError Nat)
dispatchEvents Z _ = pure (Right 0)
dispatchEvents (S n) handle = do
  next <- pollEvent
  case next of
    Left err => pure (Left err)
    Right Nothing => pure (Right 0)
    Right (Just event) => do
      result <- handle event
      case result of
        Left err => pure (Left err)
        Right () => do
          remaining <- dispatchEvents n handle
          pure (map S remaining)

||| Runs a blocking event loop until the application returns Stop or an error.
||| This intentionally non-total loop is for applications, not retained C callbacks.
|||
export covering
runEventLoop : state -> (state -> Event -> IO (Either SDLError (LoopStep state result))) -> IO (Either SDLError result)
runEventLoop state handle = do
  next <- waitEvent
  case next of
    Left err => pure (Left err)
    Right event => do
      step <- handle state event
      case step of
        Left err => pure (Left err)
        Right (Stop result) => pure (Right result)
        Right (Continue value) => runEventLoop value handle
