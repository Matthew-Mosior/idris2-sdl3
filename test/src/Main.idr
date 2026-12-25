module Main

import Data.Fin
import SDL3
import SDL3.Raw
import SDL3.Internal.Memory
import System
import VideoChecks
import RenderChecks
import SurfaceChecks
import EventChecks
import DeviceChecks
import AudioChecks
import GPUChecks
import IOChecks
import FilesystemChecks
import StorageChecks
import CallbackChecks
import ThreadingChecks
import AsyncIOChecks
import LifecycleChecks
import RemainingChecks
import ReleaseChecks

%default covering

||| Fails the test process when an assertion is false.
|||
checkTrue : String -> Bool -> IO ()
checkTrue label True = pure ()
checkTrue label False = die ("FAILED: " ++ label)

||| Extracts an expected successful result or fails the test.
|||
expect : Either SDLError a -> IO a
expect (Right value) = pure value
expect (Left err) = die (show err)

||| Checks that an operation returns a structured failure.
|||
expectFailure : Either SDLError a -> IO ()
expectFailure (Left _) = pure ()
expectFailure (Right _) = die "Expected SDL failure"

||| Exercises typed properties, byte buffers and escaped aliases.
|||
checks : IO (Either SDLError ())
checks = do
  escaped <- withProperties $ \props => do
    expect !(setStringProperty props "test.string" "café %s")
    value <- expect !(getStringProperty props "test.string")
    checkTrue "copied UTF-8" (value == Just "café %s")
    expect !(setNumberProperty props "test.number" (-9223372036854775807))
    number <- expect !(getNumberProperty props "test.number" 0)
    checkTrue "signed property" (number == -9223372036854775807)
    expect !(setFloatProperty props "test.float" 1.25)
    floatValue <- expect !(getFloatProperty props "test.float" 0)
    checkTrue "float property" (floatValue == 1.25)
    expect !(setBooleanProperty props "test.bool" True)
    boolValue <- expect !(getBooleanProperty props "test.bool" False)
    checkTrue "bool property" boolValue
    expectFailure !shutdown
    pure (Right props)
  props <- expect escaped
  expectFailure !(hasProperty props "test.string")
  buffer <- expect !(withBytes 4 $ \bytes => do
    initial <- expect !(readByte bytes FZ)
    checkTrue "zeroed" (initial == 0)
    expect !(writeByte bytes (FS (FS (FS FZ))) 255)
    final <- expect !(readByte bytes (FS (FS (FS FZ))))
    checkTrue "write" (final == 255)
    pure (Right bytes))
  expectFailure !(readByte buffer FZ)
  expect !(withBytes 0 (\_ => pure (Right ())))
  expectFailure !(withProperties {a = ()} (\_ => pure (Left (MkSDLError "test" "intentional"))))
  pure (Right ())

||| Tests the ABI and synchronous C-to-Idris callback path.
|||
abi : IO ()
abi = do
  signed <- primIO (prim__echoSigned (-9223372036854775807))
  unsigned <- primIO (prim__echoUnsigned 18446744073709551615)
  double <- primIO (prim__echoDouble 1.25)
  text <- primIO (prim__echoString "café") >>= takeString
  callback <- primIO (prim__callbackProbe (\n => toPrim (pure (n + 1))) 41)
  checkTrue "Int64" (signed == -9223372036854775807)
  checkTrue "Bits64" (unsigned == 18446744073709551615)
  checkTrue "Double" (double == 1.25)
  checkTrue "UTF-8" (text == Just "café")
  checkTrue "callback" (callback == 42)

||| Executes the SDL foundation integration checks.
|||
covering
main : IO ()
main = do
  expect !prepareMain
  abi
  releaseChecks
  setError "literal %s"
  checkTrue "error snapshot" (!getError == "literal %s")
  clearError
  expect !(withSDL [Events, Events] checks)
  flags <- initialized [Events]
  checkTrue "subsystem released" (flags == 0)
  t <- ticksNS
  delay 1
  later <- ticksNS
  checkTrue "timer" (later >= t)
  videoChecks
  renderChecks
  surfaceChecks
  eventChecks
  deviceChecks
  audioChecks
  ioChecks
  filesystemChecks
  storageChecks
  callbackChecks
  threadingChecks
  asyncIOChecks
  lifecycleChecks
  remainingChecks
  gpuChecks
  expect !shutdown
  putStrLn "Idris2 SDL3 foundation, video, rendering, surface, event, device, audio, GPU, I/O, filesystem, storage, callback, threading, async I/O lifecycle and remaining API checks PASSED"
