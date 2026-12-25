module Main

import SDL3
import System

%default covering

||| A small device-independent application with explicit init and cleanup.
|||
callbacks : AppCallbacks Nat
callbacks = MkAppCallbacks
  (pure (Right 0))
  (\_, state, _ => pure (Right (ContinueApp state)))
  (\_, state => do
    putStrLn ("Frame " ++ show (S state))
    pure (Right (ContinueApp (S state))))
  (\_, state, _ => do
    putStrLn ("Cleaned up after " ++ show state ++ " frames")
    pure (the (Either SDLError ()) (Right ())))

||| Prepares SDL on the initial thread and runs at most three frames.
|||
main : IO ()
main = do
  Right () <- prepareMain | Left err => die (show err)
  platform <- getPlatformName
  case platform of
    Left err => putStrLn (show err)
    Right name => putStrLn ("Platform: " ++ name)
  result <- runApplication (MkAppLoopConfig 64 1 (Just 3) StopOnQuit) [] callbacks
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (Right _, Left err) => die (show err)
    (Right _, Right ()) => pure ()
