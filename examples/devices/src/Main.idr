module Main

import SDL3
import System

%default covering

||| Lists connected gamepads, ignoring a device that disappears during discovery.
|||
listDevices : List JoystickID -> IO ()
listDevices [] = pure ()
listDevices (id :: rest) = do
  case !(getGamepadNameForID id) of
    Left err => putStrLn (show err)
    Right name => putStrLn (show id.value ++ ": " ++ name)
  listDevices rest

||| Demonstrates a scoped virtual gamepad with no physical controller.
|||
demo : IO (Either SDLError ())
demo = withVirtualJoystick
  (MkVirtualJoystickConfig "Idris2 demo gamepad" 0 0 StandardGamepad) $ \virtual =>
    withGamepad (virtualJoystickID virtual) $ \pad => do
      case !getGamepads of
        Left err => pure (Left err)
        Right ids => do
          listDevices ids
          case !(setVirtualGamepadAxis virtual LeftX 16384) of
            Left err => pure (Left err)
            Right () => case !updateGamepads of
              Left err => pure (Left err)
              Right () => case !(getGamepadAxis pad LeftX) of
                Left err => pure (Left err)
                Right value => do
                  putStrLn ("Virtual left stick X: " ++ show value)
                  pure (Right ())

||| Sets up SDL and runs the virtual device demonstration.
|||
main : IO ()
main = do
  case !prepareMain of
    Left err => die (show err)
    Right () => do
      case !(setHint "SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS" "1") of
        Left err => die (show err)
        Right () => do
          result <- demo
          stopped <- shutdown
          case (result, stopped) of
            (Left err, _) => die (show err)
            (_, Left err) => die (show err)
            (Right (), Right ()) => pure ()
