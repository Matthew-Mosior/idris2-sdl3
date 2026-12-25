module SDL3.Lifecycle

import SDL3.App
import SDL3.Callbacks
import SDL3.Error
import SDL3.Events
import SDL3.Init
import SDL3.Raw
import SDL3.Timer

%default total

||| Application and system-change events understood by lifecycle clients.
|||
public export
data LifecycleKind = AppQuitRequested | AppTerminating | AppLowMemory
                   | AppWillBackground | AppDidBackground | AppWillForeground
                   | AppDidForeground | AppLocaleChanged | AppThemeChanged | AppClipboardChanged

||| A copied lifecycle notification with its original timestamp.
|||
public export
record LifecycleNotice where
  constructor MkLifecycleNotice
  lifecycleKind : LifecycleKind
  timestampNS : Bits64

||| The observed phase, not a guarantee that an OS process remains runnable.
|||
public export
data ApplicationPhase = AppForeground | AppSuspending | AppBackground | AppResuming | AppEnding

public export
Eq ApplicationPhase where
  AppForeground == AppForeground = True
  AppSuspending == AppSuspending = True
  AppBackground == AppBackground = True
  AppResuming == AppResuming = True
  AppEnding == AppEnding = True
  _ == _ = False

||| Classifies an ordinary copied SDL event kind.
|||
export
classifyLifecycle : EventKind -> Maybe LifecycleKind
classifyLifecycle QuitRequested = Just AppQuitRequested
classifyLifecycle Terminating = Just AppTerminating
classifyLifecycle LowMemory = Just AppLowMemory
classifyLifecycle WillEnterBackground = Just AppWillBackground
classifyLifecycle DidEnterBackground = Just AppDidBackground
classifyLifecycle WillEnterForeground = Just AppWillForeground
classifyLifecycle DidEnterForeground = Just AppDidForeground
classifyLifecycle LocaleChanged = Just AppLocaleChanged
classifyLifecycle SystemThemeChanged = Just AppThemeChanged
classifyLifecycle ClipboardUpdate = Just AppClipboardChanged
classifyLifecycle _ = Nothing

||| Extracts a lifecycle notification from an ordinary event.
|||
export
lifecycleFromEvent : Event -> Maybe LifecycleNotice
lifecycleFromEvent event = map (\kind => MkLifecycleNotice kind event.timestamp) (classifyLifecycle event.kind)

||| Searches the finite list of relevant native event codes.
|||
findLifecycle : List EventKind -> EventTypeCode -> IO (Maybe LifecycleKind)
findLifecycle [] _ = pure Nothing
findLifecycle (kind :: rest) code = do
  candidate <- eventKindCode kind
  if candidate == Just code then pure (classifyLifecycle kind)
     else findLifecycle rest code

||| Interprets a Phase 7A copied event-watch notification.
||| Deferred delivery is not a substitute for immediate native suspension handling.
|||
export
lifecycleFromNotice : EventNotice -> IO (Maybe LifecycleNotice)
lifecycleFromNotice notice = do
  kind <- findLifecycle
    [QuitRequested, Terminating, LowMemory, WillEnterBackground, DidEnterBackground,
     WillEnterForeground, DidEnterForeground, LocaleChanged, SystemThemeChanged, ClipboardUpdate]
    notice.eventType
  pure (map (\k => MkLifecycleNotice k notice.timestampNS) kind)

||| Updates the observed phase, tolerating duplicate and missing notifications.
||| Termination is absorbing and ordinary change notifications do not alter the phase.
|||
public export
advanceApplicationPhase : ApplicationPhase -> LifecycleKind -> ApplicationPhase
advanceApplicationPhase AppEnding _ = AppEnding
advanceApplicationPhase _ AppTerminating = AppEnding
advanceApplicationPhase _ AppWillBackground = AppSuspending
advanceApplicationPhase _ AppDidBackground = AppBackground
advanceApplicationPhase _ AppWillForeground = AppResuming
advanceApplicationPhase _ AppDidForeground = AppForeground
advanceApplicationPhase phase _ = phase

||| An actual lifecycle transition received by an external native platform host.
|||
public export
data HostLifecycle = HostWillBackground | HostDidBackground | HostWillForeground
                   | HostDidForeground | HostLowMemory | HostTerminating

||| Converts a host notification into a stable shim selector.
|||
hostTag : HostLifecycle -> Bits32
hostTag HostWillBackground = 0
hostTag HostDidBackground = 1
hostTag HostWillForeground = 2
hostTag HostDidForeground = 3
hostTag HostLowMemory = 4
hostTag HostTerminating = 5

||| Forwards an external host notification to SDL, with the event subsystem live.
||| Ordinary SDL windows already have lifecycle integration. Do not duplicate it.
|||
export
notifyHostLifecycle : HostLifecycle -> IO (Either SDLError ())
notifyHostLifecycle notification = withEventsCheck "host lifecycle" $
  check "host lifecycle" (prim__hostLifecycle (hostTag notification))

||| Whether a quit request stops the loop after it is delivered.
||| Native termination always stops the loop.
|||
public export
data QuitPolicy = StopOnQuit | DeliverQuit

||| Bounded event processing and optional iteration limit for desktop runners.
|||
public export
record AppLoopConfig where
  constructor MkAppLoopConfig
  eventsPerFrame : Nat
  frameDelayMS : Bits32
  maximumFrames : Maybe Nat
  quitPolicy : QuitPolicy

||| Ordinary desktop defaults. Applications may supply a different delay or frame cap.
|||
public export
defaultAppLoopConfig : AppLoopConfig
defaultAppLoopConfig = MkAppLoopConfig 64 1 Nothing StopOnQuit

||| Application callbacks receive the latest lifecycle phase and completed frame count.
|||
public export
record AppLoopContext where
  constructor MkAppLoopContext
  phase : ApplicationPhase
  completedFrames : Nat

||| A successful callback can continue or stop using an updated state.
|||
public export
data AppDecision state = ContinueApp state | FinishApp state

||| Why the managed loop stopped, including callback or event errors.
|||
public export
data AppExitReason = AppFinished | AppQuitEvent | AppTerminationEvent
                   | AppFrameLimit | AppFailed SDLError

||| Main-thread callbacks analogous to application init, event, iterate and quit.
||| They are never registered as native SDL callbacks.
|||
public export
record AppCallbacks state where
  constructor MkAppCallbacks
  initializeApp : IO (Either SDLError state)
  handleAppEvent : AppLoopContext -> state -> Event -> IO (Either SDLError (AppDecision state))
  iterateApp : AppLoopContext -> state -> IO (Either SDLError (AppDecision state))
  cleanupApp : AppLoopContext -> state -> AppExitReason -> IO (Either SDLError ())

||| Internal loop continuation or final state with its stop reason.
|||
data LoopProgress state = More AppLoopContext state | Done AppLoopContext state AppExitReason

||| Updates context from a copied application event.
|||
updateContext : AppLoopContext -> Event -> AppLoopContext
updateContext context event = case lifecycleFromEvent event of
  Nothing => context
  Just notice => MkAppLoopContext (advanceApplicationPhase context.phase notice.lifecycleKind) context.completedFrames

||| Applies the host termination and configured quit policy after event delivery.
|||
eventStop : QuitPolicy -> EventKind -> Maybe AppExitReason
eventStop _ Terminating = Just AppTerminationEvent
eventStop StopOnQuit QuitRequested = Just AppQuitEvent
eventStop _ _ = Nothing

||| Processes at most the frame's event budget without consuming later events after a stop.
|||
dispatchFrame : Nat -> QuitPolicy -> AppCallbacks state -> AppLoopContext -> state -> IO (LoopProgress state)
dispatchFrame Z _ _ context value = pure (More context value)
dispatchFrame (S remaining) policy callbacks context value = do
  result <- pollEvent
  case result of
    Left err => pure (Done context value (AppFailed err))
    Right Nothing => pure (More context value)
    Right (Just event) => do
      let current = updateContext context event
      decision <- callbacks.handleAppEvent current value event
      case decision of
        Left err => pure (Done current value (AppFailed err))
        Right (FinishApp updated) => pure (Done current updated (maybe AppFinished id (eventStop policy event.kind)))
        Right (ContinueApp updated) =>
          case eventStop policy event.kind of
            Just reason => pure (Done current updated reason)
            Nothing => dispatchFrame remaining policy callbacks current updated

||| Checks the optional frame limit before another event/iteration cycle.
|||
atFrameLimit : Maybe Nat -> Nat -> Bool
atFrameLimit Nothing _ = False
atFrameLimit (Just maximum) frames = frames >= maximum

||| Runs the application-controlled desktop loop with fair bounded event dispatch.
|||
covering
runFrames : AppLoopConfig -> AppCallbacks state -> AppLoopContext -> state -> IO (LoopProgress state)
runFrames config callbacks context value =
  if atFrameLimit config.maximumFrames context.completedFrames
     then pure (Done context value AppFrameLimit)
     else do
       events <- dispatchFrame config.eventsPerFrame config.quitPolicy callbacks context value
       case events of
         Done current updated reason => pure (Done current updated reason)
         More current updated => do
           iteration <- callbacks.iterateApp current updated
           let next = MkAppLoopContext current.phase (S current.completedFrames)
           case iteration of
             Left err => pure (Done current updated (AppFailed err))
             Right (FinishApp final) => pure (Done next final AppFinished)
             Right (ContinueApp final) =>
               if atFrameLimit config.maximumFrames next.completedFrames
                  then pure (Done next final AppFrameLimit)
                  else do
                    if config.frameDelayMS == 0 then pure () else delay config.frameDelayMS
                    runFrames config callbacks next final

||| Preserves callback failure while reporting a secondary cleanup failure.
|||
finishResult : AppExitReason -> Either SDLError () -> Either SDLError AppExitReason
finishResult (AppFailed err) (Right ()) = Left err
finishResult (AppFailed err) (Left cleanup) =
  Left (MkSDLError err.operation (err.message ++ " (application cleanup: " ++ show cleanup ++ ")"))
finishResult reason (Right ()) = Right reason
finishResult _ (Left cleanup) = Left cleanup

||| Calls cleanup after every returned exit following successful initialization.
|||
covering
runInitialized : AppLoopConfig -> AppCallbacks state -> IO (Either SDLError AppExitReason)
runInitialized config callbacks = do
  initial <- callbacks.initializeApp
  case initial of
    Left err => pure (Left err)
    Right value => do
      outcome <- runFrames config callbacks (MkAppLoopContext AppForeground 0) value
      case outcome of
        Done context final reason => finishResult reason <$> callbacks.cleanupApp context final reason
        More context final => finishResult AppFinished <$> callbacks.cleanupApp context final AppFinished

||| Runs a desktop application lifecycle on the main thread.
||| Acquires and releases SDL subsystem references, including Events. Call prepareMain first.
||| Place scoped native resources around the runner, not in an escaping init result.
||| Cleanup is called once after successful init for every returned result.
|||
export
covering
runApplication : AppLoopConfig -> List Subsystem -> AppCallbacks state -> IO (Either SDLError AppExitReason)
runApplication config systems callbacks =
  if config.eventsPerFrame == 0 || config.eventsPerFrame > 4096
     then pure (Left (MkSDLError "runApplication" "Event budget must be between 1 and 4096"))
     else do
       main <- requireMainThread "runApplication"
       case main of
         Left err => pure (Left err)
         Right () => do
           claimed <- check "runApplication" prim__appLoopEnter
           case claimed of
             Left err => pure (Left err)
             Right () => do
               result <- withSDL (Events :: systems) (runInitialized config callbacks)
               primIO prim__appLoopLeave
               pure result
