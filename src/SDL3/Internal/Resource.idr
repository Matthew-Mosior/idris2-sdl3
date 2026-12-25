module SDL3.Internal.Resource

import Data.IORef
import SDL3.Raw
import SDL3.Error
import SDL3.App

%default total

||| A main-thread-confined resource slot. Copies share the same closed state.
|||
export
record Resource a where
  constructor MkResource
  slot : IORef (Maybe a)

||| Creates a live resource slot.
|||
export
newResource : a -> IO (Resource a)
newResource value = MkResource <$> newIORef (Just value)

||| Runs an operation while the resource is live on the main thread.
|||
export
useResource : String -> Resource a -> (a -> IO (Either SDLError b)) -> IO (Either SDLError b)
useResource op (MkResource slot) action = do
  main <- requireMainThread op
  case main of
    Left err => pure (Left err)
    Right () => do
      value <- readIORef slot
      case value of
        Nothing => pure (Left (MkSDLError op "Resource is closed"))
        Just resource => action resource

||| Invalidates all aliases before releasing the resource. Internal main-thread operation.
|||
export
closeResource : Resource a -> (a -> IO ()) -> IO ()
closeResource (MkResource slot) release = do
  value <- readIORef slot
  writeIORef slot Nothing
  case value of
    Nothing => pure ()
    Just resource => release resource

||| Brackets a main-thread resource across both returned success and failure.
|||
export
withResource : IO (Either SDLError a) -> (a -> IO ()) -> (Resource a -> IO (Either SDLError b)) -> IO (Either SDLError b)
withResource acquire release action = do
  main <- requireMainThread "withResource"
  case main of
    Left err => pure (Left err)
    Right () => do
      result <- acquire
      case result of
        Left err => pure (Left err)
        Right value => do
          resource <- newResource value
          primIO prim__enterScope
          output <- action resource
          closeResource resource release
          primIO prim__leaveScope
          pure output
