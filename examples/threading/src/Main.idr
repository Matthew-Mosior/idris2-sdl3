module Main

import SDL3
import System

%default covering

||| Sequences returned SDL results, preserving scope cleanup.
|||
next : IO (Either SDLError a) -> (a -> IO (Either SDLError result)) -> IO (Either SDLError result)
next operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Two native workers and the main thread update the same atomic cell.
|||
atomicExample : IO (Either SDLError ())
atomicExample = withAtomicInt 0 $ \counter =>
  withAtomicIntWorker counter "counter-a" 10000 1 $ \first =>
    withAtomicIntWorker counter "counter-b" 10000 1 $ \second =>
      next (addAtomicInt counter 1) $ \_ =>
        next (joinNativeThread second) $ \_ =>
          next (joinNativeThread first) $ \_ =>
            next (getAtomicInt counter) $ \value => do
              putStrLn ("Atomic count: " ++ show value)
              pure (Right ())

||| Waits for a native semaphore signal and joins the worker.
|||
semaphoreExample : IO (Either SDLError ())
semaphoreExample = withSemaphore 0 $ \sem =>
  withSemaphoreSignalWorker sem "semaphore-signal" 10 $ \worker =>
    next (waitSemaphoreTimeout sem 5000) $ \acquired =>
      if acquired
         then next (joinNativeThread worker) $ \status => do
                putStrLn ("Semaphore signaled, worker status: " ++ show status)
                pure (Right ())
         else pure (Left (MkSDLError "example" "Timed out waiting for semaphore"))

||| Runs the example without initializing a video or audio device.
|||
main : IO ()
main = do
  result <- next prepareMain (\_ => next atomicExample (\_ => semaphoreExample))
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (Right (), Left err) => die (show err)
    (Right (), Right ()) => pure ()
