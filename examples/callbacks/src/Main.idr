module Main

import SDL3
import System

%default covering

||| Sequences a returned result without raising an exception.
|||
next : IO (Either SDLError a) -> (a -> IO (Either SDLError result)) -> IO (Either SDLError result)
next operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Demonstrates an event watch and independently consumes the original SDL event.
|||
watchExample : IO (Either SDLError ())
watchExample = withEventWatch 16 $ \watch =>
  next registerUserEvent $ \event =>
    next (pushUserEvent event Nothing 42) $ \_ =>
      next (dispatchCallbacks 16 watch $ \(ObservedEvent notice) => do
        putStrLn ("Observed event " ++ show notice.eventType ++ " at " ++ show notice.timestampNS)
        pure (Right ())) $ \count =>
          next (getQueuedEvent (OnlyEvent (registeredEventCode event))) $ \_ => do
            putStrLn ("Notifications dispatched: " ++ show count)
            pure (Right ())

||| Captures native log output, then prints copied messages on the main thread.
|||
logExample : IO (Either SDLError ())
logExample = withLogCapture 16 $ \logs => do
  logMessage 0 Critical "Retained callback example"
  next (dispatchCallbacks 16 logs $ \(CapturedLog notice) => do
    putStrLn ("Captured: " ++ notice.message)
    pure (Right ())) (\_ => pure (Right ()))

||| Runs the device-independent examples with deterministic scope cleanup.
|||
main : IO ()
main = do
  result <- next prepareMain (\_ => next watchExample (\_ => logExample))
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (Right (), Left err) => die (show err)
    (Right (), Right ()) => pure ()
