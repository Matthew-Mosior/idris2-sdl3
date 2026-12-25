module Main

import SDL3
import System

%default covering

||| Prints a discovery path or its diagnostic without mutating the filesystem.
|||
showDiscovery : String -> IO (Either SDLError String) -> IO ()
showDiscovery label operation = do
  result <- operation
  case result of
    Left err => putStrLn (label ++ " unavailable: " ++ show err)
    Right path => putStrLn (label ++ ": " ++ path)

||| Shows up to twenty immediate directory entries using the native callback.
|||
inspectDirectory : String -> IO (Either SDLError ())
inspectDirectory path = do
  putStrLn ("Directory: " ++ path)
  result <- foldDirectory path (the Nat 0) $ \count, entry => do
    info <- getPathInfo (directoryEntryPath entry)
    case info of
      Left err => putStrLn (entry.name ++ " (metadata unavailable: " ++ show err ++ ")")
      Right meta => putStrLn (entry.name ++ " [" ++ show meta.kind ++ "]" ++
        if meta.kind == PathFile then " " ++ show meta.size ++ " bytes" else "")
    let next = S count
    pure (Right (if next >= 20 then StopDirectory next else ContinueDirectory next))
  case result of
    Left err => pure (Left err)
    Right info => do
      putStrLn ("Entries shown: " ++ show info.value ++ if info.stopped then " (stopped at limit)" else "")
      matches <- globDirectoryWithin 1000 path (Just "*.idr") GlobCaseSensitive
      case matches of
        Left err => pure (Left err)
        Right names => do
          putStrLn ("Idris source matches: " ++ show (length names))
          traverse_ putStrLn names
          pure (Right ())

||| Runs a read-only filesystem example for an optional caller-supplied directory.
|||
runExample : List String -> IO (Either SDLError ())
runExample args = do
  showDiscovery "Application base" getBasePath
  showDiscovery "Home" (getUserFolder FolderHome)
  case args of
    _ :: path :: _ => inspectDirectory path
    _ => do
      cwd <- getCurrentDirectory
      case cwd of
        Left err => pure (Left err)
        Right path => inspectDirectory path

||| Prepares SDL and runs the example without a window, GPU or audio device.
|||
main : IO ()
main = do
  ready <- prepareMain
  result <- the (IO (Either SDLError ())) $ case ready of
    Left err => pure (Left err)
    Right () => runExample !getArgs
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (Right (), Left err) => die (show err)
    (Right (), Right ()) => pure ()
