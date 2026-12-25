module SDL3.Callbacks

import Data.IORef
import SDL3.App
import SDL3.Audio
import SDL3.Error
import SDL3.Events
import SDL3.Init
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Raw

%default total

||| The native source of copied, deferred callback notifications.
|||
public export
data CallbackSource = WatchEvents | CaptureLogs | AudioGet | AudioPut

||| A copied event watch notification. Event payloads remain in the SDL event queue.
|||
public export
record EventNotice where
  constructor MkEventNotice
  eventType : EventTypeCode
  timestampNS : Bits64

||| A copied native log notification with a bounded UTF-8 message.
|||
public export
record LogNotice where
  constructor MkLogNotice
  category : Int32
  nativePriority : Bits32
  message : String
  truncated : Bool

||| Approximate byte counts from SDL's audio stream callback.
||| Get counts refer to input bytes and put counts to output bytes.
|||
public export
record AudioNotice where
  constructor MkAudioNotice
  additionalBytes : Int32
  totalBytes : Int32

||| A source-indexed notification. No native event or stream pointer escapes.
|||
public export
data CallbackNotice : CallbackSource -> Type where
  ObservedEvent : EventNotice -> CallbackNotice WatchEvents
  CapturedLog : LogNotice -> CallbackNotice CaptureLogs
  AudioRequested : AudioNotice -> CallbackNotice AudioGet
  AudioProvided : AudioNotice -> CallbackNotice AudioPut

||| Snapshot of queue occupancy and its saturating overflow counter.
||| Contention drops are process-wide and are queried separately.
|||
public export
record CallbackStats where
  constructor MkCallbackStats
  capacity : Nat
  pending : Nat
  overflowDrops : Nat

||| A scoped queue of copied notifications with a shared invalidatable handle.
|||
export
data CallbackQueue : CallbackSource -> Type where
  MkCallbackQueue : (origin : CallbackSource) -> Nat -> Resource AnyPtr -> CallbackQueue origin

||| Synchronous filtering decisions supported without running an Idris callback.
|||
public export
data EventFilterPolicy = DropEventType EventTypeCode | AllowEventType EventTypeCode

||| Produces a structured validation failure.
|||
invalid : String -> String -> IO (Either SDLError a)
invalid op message = pure (Left (MkSDLError op message))

||| Preserves the callback error as primary when cleanup also fails.
|||
combineClose : Either SDLError a -> Either SDLError () -> Either SDLError a
combineClose result (Right ()) = result
combineClose (Right _) (Left err) = Left err
combineClose (Left err) (Left cleanup) =
  Left (MkSDLError err.operation (err.message ++ " (callback cleanup: " ++ show cleanup ++ ")"))

||| Wraps a scoped resource whose release can report failure.
|||
withCheckedResource : IO (Either SDLError r) -> (r -> IO (Either SDLError ())) ->
                      (Resource r -> IO (Either SDLError a)) -> IO (Either SDLError a)
withCheckedResource acquire release action = do
  closed <- newIORef (Right ())
  result <- withResource acquire
    (\value => do
      outcome <- release value
      writeIORef closed outcome)
    action
  cleanup <- readIORef closed
  pure (combineClose result cleanup)

||| Registers a native retained trampoline, never a retained Idris closure.
|||
withQueue : (origin : CallbackSource) -> Nat -> String ->
            (Bits32 -> PrimIO AnyPtr) ->
            (CallbackQueue origin -> IO (Either SDLError a)) -> IO (Either SDLError a)
withQueue origin n op acquire action =
  if n == 0 || n > 4096
    then invalid op "Callback capacity must be 1..4096"
    else withCheckedResource (openNative op (acquire (cast n)))
      (\ptr => check "callback cleanup" (prim__callbackClose ptr))
      (action . MkCallbackQueue origin n)

||| Registers an event watch and owns an event-subsystem reference for its lifetime.
||| Multiple independent watches are allowed. Notifications do not consume SDL events.
|||
export
withEventWatch : Nat -> (CallbackQueue WatchEvents -> IO (Either SDLError a)) ->
                 IO (Either SDLError a)
withEventWatch n action = withSDL [SDL3.Init.Events] $
  withQueue WatchEvents n "SDL_AddEventWatch" prim__callbackOpenWatch action

||| Replaces native log output during the scope and restores it on return.
||| Only one managed log capture may be live at once. It does not chain output.
|||
export
withLogCapture : Nat -> (CallbackQueue CaptureLogs -> IO (Either SDLError a)) ->
                 IO (Either SDLError a)
withLogCapture n = withQueue CaptureLogs n "SDL_SetLogOutputFunction" prim__callbackOpenLog

||| Observes data requests on a live managed audio stream.
||| The deferred notice cannot supply data for the native request that produced it.
|||
export
withAudioGetNotifications : AudioStream -> Nat ->
                            (CallbackQueue AudioGet -> IO (Either SDLError a)) ->
                            IO (Either SDLError a)
withAudioGetNotifications stream n action =
  unsafeWithAudioStreamPtr "SDL_SetAudioStreamGetCallback" stream $ \ptr =>
    withQueue AudioGet n "SDL_SetAudioStreamGetCallback" (prim__callbackOpenAudio ptr 0) action

||| Observes data additions on a live managed audio stream.
||| Only one managed registration per stream and direction is allowed.
|||
export
withAudioPutNotifications : AudioStream -> Nat ->
                            (CallbackQueue AudioPut -> IO (Either SDLError a)) ->
                            IO (Either SDLError a)
withAudioPutNotifications stream n action =
  unsafeWithAudioStreamPtr "SDL_SetAudioStreamPutCallback" stream $ \ptr =>
    withQueue AudioPut n "SDL_SetAudioStreamPutCallback" (prim__callbackOpenAudio ptr 1) action

||| Converts a declarative event filter to a fixed-width native policy.
|||
filterTags : EventFilterPolicy -> (Bits32, Bits32)
filterTags (DropEventType (MkEventTypeCode value)) = (0, value)
filterTags (AllowEventType (MkEventTypeCode value)) = (1, value)

||| Applies an immutable native event type filter for the duration of an action.
||| Refuses an existing filter rather than replacing another owner's callback.
|||
export
withEventFilter : EventFilterPolicy -> IO (Either SDLError a) -> IO (Either SDLError a)
withEventFilter policy action = withSDL [SDL3.Init.Events] $
  let (mode, code) = filterTags policy in
    withCheckedResource (check "SDL_SetEventFilter" (prim__callbackFilterOpen mode code))
      (\_ => check "SDL_SetEventFilter (remove)" prim__callbackFilterClose)
      (\_ => action)

||| Copies the two signed counts in the native audio notice.
|||
decodeAudioNotice : AnyPtr -> IO AudioNotice
decodeAudioNotice ptr = do
  additional <- primIO (prim__callbackFirst ptr)
  totalCount <- primIO (prim__callbackSecond ptr)
  pure (MkAudioNotice (cast additional) (cast totalCount))

||| Decodes a scratch record into a source-indexed Idris value.
||| All data is copied before another queue operation can reuse the scratch slot.
|||
decodeNotice : (origin : CallbackSource) -> AnyPtr -> IO (Either SDLError (CallbackNotice origin))
decodeNotice WatchEvents ptr = do
  code <- primIO (prim__callbackCode ptr)
  stamp <- primIO (prim__callbackTimestamp ptr)
  pure (Right (ObservedEvent (MkEventNotice (MkEventTypeCode code) stamp)))
decodeNotice CaptureLogs ptr = do
  category <- primIO (prim__callbackFirst ptr)
  priority <- primIO (prim__callbackCode ptr)
  truncated <- primIO (prim__callbackTruncated ptr)
  msg <- checkedString "callback log copy" (prim__callbackText ptr)
  pure (map (\text => CapturedLog (MkLogNotice (cast category) priority text (truncated /= 0))) msg)
decodeNotice AudioGet ptr = Right . AudioRequested <$> decodeAudioNotice ptr
decodeNotice AudioPut ptr = Right . AudioProvided <$> decodeAudioNotice ptr

||| Removes at most one notification. An empty live queue returns Right Nothing.
||| The callback itself never calls Idris or waits for this consumer.
|||
export
pollCallback : CallbackQueue origin -> IO (Either SDLError (Maybe (CallbackNotice origin)))
pollCallback (MkCallbackQueue origin _ resource) = useResource "pollCallback" resource $ \ptr => do
  notice <- primIO (prim__callbackPop ptr)
  null <- primIO (prim__isNull notice)
  if null /= 0 then pure (Right Nothing)
    else map (map Just) (decodeNotice origin notice)

||| Takes an occupancy/overflow snapshot without dequeuing notifications.
|||
export
getCallbackStats : CallbackQueue origin -> IO (Either SDLError CallbackStats)
getCallbackStats (MkCallbackQueue _ n resource) = useResource "getCallbackStats" resource $ \ptr => do
  stats <- primIO (prim__callbackStats ptr)
  pending <- primIO (prim__callbackStatAt stats 0)
  dropped <- primIO (prim__callbackStatAt stats 1)
  pure (Right (MkCallbackStats n (cast pending) (cast dropped)))

||| Reads the process-wide contention drop counter modulo 2^32.
||| A contended producer does not wait and cannot safely attribute a drop to a queue.
|||
export
callbackContentionDrops : IO Bits32
callbackContentionDrops = primIO prim__callbackContention

||| Drains at most the requested number of notifications in FIFO order.
|||
export
drainCallbacks : Nat -> CallbackQueue origin ->
                 IO (Either SDLError (List (CallbackNotice origin)))
drainCallbacks Z _ = pure (Right [])
drainCallbacks (S n) queue = do
  next <- pollCallback queue
  case next of
    Left err => pure (Left err)
    Right Nothing => pure (Right [])
    Right (Just notice) => map (map (notice ::)) (drainCallbacks n queue)

||| Dispatches at most the requested number of notifications on the calling main thread.
||| Stops on a returned handler error without consuming subsequent notifications.
|||
export
dispatchCallbacks : Nat -> CallbackQueue origin ->
                    (CallbackNotice origin -> IO (Either SDLError ())) ->
                    IO (Either SDLError Nat)
dispatchCallbacks Z _ _ = pure (Right 0)
dispatchCallbacks (S n) queue handle = do
  next <- pollCallback queue
  case next of
    Left err => pure (Left err)
    Right Nothing => pure (Right 0)
    Right (Just notice) => do
      result <- handle notice
      case result of
        Left err => pure (Left err)
        Right () => map (map S) (dispatchCallbacks n queue handle)
