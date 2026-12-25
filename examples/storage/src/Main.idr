module Main

import Data.Fin
import SDL3
import System

%default covering

||| Sequences operations while propagating errors.
|||
next : IO (Either SDLError a) -> (a -> IO (Either SDLError result)) -> IO (Either SDLError result)
next operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Checks readiness once. Real applications can poll from their main loop.
|||
whenReady : Storage permission -> IO (Either SDLError a) -> IO (Either SDLError a)
whenReady storage action = next (storageReady storage) $ \ready =>
  if ready then action
    else pure (Left (MkSDLError "storage example" "Not ready; poll from your event loop"))

||| Lists at most ten entries in read-only application content storage.
|||
inspectTitle : IO (Either SDLError ())
inspectTitle = withTitleStorage Nothing Nothing $ \storage =>
  whenReady storage $ do
    result <- foldStorageDirectory storage "" (the Nat 0) $ \count, entry => do
      putStrLn (directoryEntryPath entry)
      let n = S count
      pure (Right (if n >= 10 then StopDirectory n else ContinueDirectory n))
    pure (map (const ()) result)

||| Writes a four-byte example save only when explicitly requested.
|||
writeSave : IO (Either SDLError ())
writeSave = withUserStorage "idris2-sdl3" "StorageExample" Nothing $ \storage =>
  whenReady storage $ next (getStorageSpaceRemaining storage) $ \space =>
    if space < 4 then pure (Left (MkSDLError "storage example" "Insufficient remaining space"))
      else withBytes 4 $ \buffer =>
        next (writeByte buffer FZ 0x53) $ \_ =>
          next (writeByte buffer (FS FZ) 0x44) $ \_ =>
            next (writeByte buffer (FS (FS FZ)) 0x4c) $ \_ =>
              next (writeByte buffer (FS (FS (FS FZ))) 3) $ \_ =>
                writeStorageFile storage "phase6c-example.bin" buffer

||| Reopens the user container and reads the saved bytes with a small allocation limit.
|||
readSave : IO (Either SDLError ())
readSave = withUserStorage "idris2-sdl3" "StorageExample" Nothing $ \storage =>
  whenReady storage $ withStorageFileBytes 1024 storage "phase6c-example.bin" $ \n, _ => do
    putStrLn ("Reopened example save: " ++ show n ++ " bytes")
    pure (Right ())

||| Chooses read-only discovery by default or an explicit persistent save demo.
|||
runExample : List String -> IO (Either SDLError ())
runExample (_ :: "--write-example-save" :: []) =
  next writeSave (\_ => readSave)
runExample (_ :: []) = inspectTitle
runExample [] = inspectTitle
runExample _ = pure (Left (MkSDLError "storage example" "Usage: sdl3-storage-example [--write-example-save]"))

||| Prepares the main thread and closes all storage before shutting down SDL.
|||
main : IO ()
main = do
  result <- next prepareMain (\_ => runExample !getArgs)
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (Right (), Left err) => die (show err)
    (Right (), Right ()) => pure ()
