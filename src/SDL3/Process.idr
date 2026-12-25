module SDL3.Process

import SDL3.Environment
import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Platform
import SDL3.Raw

%default total

||| A scoped tracking object for an explicitly launched OS subprocess.
||| The subprocess itself can outlive the SDL tracking object.
|||
export
data ProcessHandle : Type where
  MkProcessHandle : Resource AnyPtr -> ProcessHandle

||| Distinguishes an unfinished process from every signed native exit code.
|||
public export
data ProcessStatus = ProcessRunning | ProcessExited Int32

||| Graceful shutdown request or immediate forced termination.
|||
public export
data ProcessTermination = RequestStop | ForceStop

||| Checks program and argument count and embedded NUL bytes.
||| The native argv builder additionally limits encoded UTF-8 bytes to one MiB.
|||
public export
validProcessArguments : String -> List String -> Bool
validProcessArguments program args =
  program /= "" && length args < 256 && all validPlatformText (program :: args)

||| Populates the native zero-terminated vector with independently copied strings.
|||
fillArguments : AnyPtr -> Bits32 -> List String -> IO (Either SDLError ())
fillArguments _ _ [] = pure (Right ())
fillArguments ptr index (arg :: rest) = do
  added <- check "process argument" (prim__argvSet ptr index arg)
  case added of
    Left err => pure (Left err)
    Right () => fillArguments ptr (index + 1) rest

||| Launches using an already populated argument vector.
|||
startProcess : Maybe Environment -> AnyPtr -> IO (Either SDLError AnyPtr)
startProcess Nothing args = openNative "SDL_CreateProcess" (prim__processStart args)
startProcess (Just env) args = unsafeWithEnvironmentPtr "process environment" env $ \ptr =>
  openNative "SDL_CreateProcessWithProperties" (prim__processStartEnv args ptr)

||| Launches a program directly, never adding a shell or parsing command text.
||| Standard input is closed and standard output and error are inherited.
||| The scope closes the tracking object but does not implicitly kill or wait.
||| Use waitProcess or stopProcess before leaving if child completion is required.
|||
export
withProcess : String -> List String -> Maybe Environment -> (ProcessHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withProcess program args environment action =
  if not (validProcessArguments program args)
     then pure (Left (MkSDLError "SDL_CreateProcess" "Invalid program or argument vector"))
     else withResource (openNative "process arguments" (prim__argvCreate (cast (S (length args)))))
            (\p => primIO (prim__argvFree p))
            (\resource => useResource "process arguments" resource $ \ptr => do
              ready <- fillArguments ptr 0 (program :: args)
              case ready of
                Left err => pure (Left err)
                Right () => withResource (startProcess environment ptr)
                  (\p => primIO (prim__processDestroy p)) (action . MkProcessHandle))

||| Reads a normalized native process status while its tracking object is live.
|||
processStatus : ProcessHandle -> Bool -> IO (Either SDLError ProcessStatus)
processStatus (MkProcessHandle resource) block = useResource "SDL_WaitProcess" resource $ \ptr =>
  withSnapshot "SDL_WaitProcess" (prim__processStatus ptr (if block then 1 else 0)) $ \snapshot => do
    exited <- primIO (prim__snapshotInt snapshot 0)
    code <- primIO (prim__snapshotInt snapshot 1)
    pure (if exited == 0 then ProcessRunning else ProcessExited (cast code))

||| Polls without waiting for process termination.
|||
export
pollProcess : ProcessHandle -> IO (Either SDLError ProcessStatus)
pollProcess process = processStatus process False

||| Explicitly blocks until the process exits. A nonzero exit code is not an SDL failure.
|||
export
waitProcess : ProcessHandle -> IO (Either SDLError Int32)
waitProcess process = do
  status <- processStatus process True
  pure (case status of
    Left err => Left err
    Right ProcessRunning => Left (MkSDLError "SDL_WaitProcess" "Process did not exit")
    Right (ProcessExited code) => Right code)

||| Requests termination. Call waitProcess separately to observe the exit.
|||
export
stopProcess : ProcessHandle -> ProcessTermination -> IO (Either SDLError ())
stopProcess (MkProcessHandle resource) mode = useResource "SDL_KillProcess" resource $ \ptr =>
  check "SDL_KillProcess" (prim__processKill ptr (case mode of RequestStop => 0; ForceStop => 1))
