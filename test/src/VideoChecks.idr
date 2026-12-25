module VideoChecks

import SDL3
import Data.Maybe
import Data.List
import System

%default covering

||| Fails when a graphics integration assertion does not hold.
|||
checkTrue : String -> Bool -> IO ()
checkTrue label True = pure ()
checkTrue label False = die ("FAILED: " ++ label)

||| Extracts a successful SDL result.
|||
expect : Either SDLError a -> IO a
expect (Right value) = pure value
expect (Left err) = die (show err)

||| Requires a returned error.
|||
expectFailure : Either SDLError a -> IO ()
expectFailure (Left _) = pure ()
expectFailure (Right _) = die "Expected SDL video failure"

||| Exercises display enumeration and copies of display properties.
|||
displayChecks : IO ()
displayChecks = do
  displays <- expect !getDisplays
  checkTrue "at least one display" (not (null displays))
  primary <- expect !getPrimaryDisplay
  checkTrue "primary display is enumerated" (elem primary displays)
  bounds <- expect !(getDisplayBounds primary)
  case bounds of
    MkRect _ _ w h => checkTrue "positive display bounds" (w > 0 && h > 0)
  desktop <- expect !(getDesktopDisplayMode primary)
  checkTrue "desktop mode dimensions" (positiveSize desktop.size)
  current <- expect !(getCurrentDisplayMode primary)
  checkTrue "current mode dimensions" (positiveSize current.size)
  _ <- expect !(getFullscreenDisplayModes primary)
  scale <- expect !(getDisplayContentScale primary)
  checkTrue "display scale" (scale > 0)

||| Exercises hidden windows without relying on actual desktop placement.
|||
windowChecks : IO (Either SDLError ())
windowChecks = do
  let config = MkWindowConfig "SDL3 Phase 2A" (MkSize 320 240) [Hidden, Resizable]
  result <- withWindow config $ \window => do
    windowID <- expect !(getWindowID window)
    live <- expect !getWindows
    checkTrue "live window ID" (elem windowID live)
    actual <- expect !(getWindowFlags window)
    checkTrue "hidden" !(hasWindowFlag actual Hidden)
    checkTrue "resizable" !(hasWindowFlag actual Resizable)
    expect !(setWindowTitle window "café SDL3")
    title <- expect !(getWindowTitle window)
    checkTrue "window title round trip" (title == "café SDL3")
    logical <- expect !(getWindowSize window)
    pixels <- expect !(getWindowSizeInPixels window)
    checkTrue "logical client size" (positiveSize logical)
    checkTrue "pixel client size" (positiveSize pixels)
    expectFailure !(setWindowSize window (MkSize 0 240))
    expectFailure !(setWindowOpacity window 2.0)
    expectFailure !shutdown
    pure (Right (window, windowID))
  (window, windowID) <- expect result
  expectFailure !(getWindowID window)
  remaining <- expect !getWindows
  checkTrue "destroyed window not enumerated" (not (elem windowID remaining))
  expectFailure !(withWindow {a = ()} (MkWindowConfig "invalid" (MkSize 0 1) [])
                             (\_ => pure (Right ())))
  expectFailure !(withWindow {a = ()} config
                  (\_ => pure (Left (MkSDLError "video test" "intentional"))))
  remaining <- expect !getWindows
  checkTrue "all test windows destroyed" (null remaining)
  pure (Right ())

||| Runs Phase 2A integration tests while preserving the outer video reference.
|||
export
videoChecks : IO ()
videoChecks = do
  drivers <- expect !getVideoDrivers
  checkTrue "at least one compiled driver" (not (null drivers))
  expectFailure !getDisplays
  expect !(withVideo $ do
    driver <- expect !getCurrentVideoDriver
    checkTrue "active video driver" (isJust driver)
    displayChecks
    windowChecks)
  flags <- initialized [SDL3.Init.Video]
  checkTrue "video subsystem released" (flags == 0)
  expectFailure !getDisplays
  -- A window owns a video reference even without an enclosing withVideo.
  expect !(withWindow (MkWindowConfig "standalone" (MkSize 64 64) [Hidden]) $
    \window => do
      _ <- expect !(getWindowID window)
      pure (Right ()))
  flags <- initialized [SDL3.Init.Video]
  checkTrue "standalone window released video" (flags == 0)
