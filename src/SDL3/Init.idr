module SDL3.Init

import Data.Bits
import SDL3.Raw
import SDL3.Error
import SDL3.App
import SDL3.Version

%default total

||| A supported SDL subsystem.
|||
public export
data Subsystem = Audio | Video | Joystick | Haptic | Gamepad | Events | Sensor | Camera

||| Maps subsystem constructors to shim tags.
|||
private
subsystemTag : Subsystem -> Bits32
subsystemTag Audio = 0
subsystemTag Video = 1
subsystemTag Joystick = 2
subsystemTag Haptic = 3
subsystemTag Gamepad = 4
subsystemTag Events = 5
subsystemTag Sensor = 6
subsystemTag Camera = 7

||| Combines native subsystem flags, ignoring duplicate entries.
|||
export
subsystemMask : List Subsystem -> IO Bits32
subsystemMask [] = pure 0
subsystemMask (x :: xs) = do
  flag <- primIO (prim__initFlag (subsystemTag x))
  rest <- subsystemMask xs
  pure (flag .|. rest)

||| Returns the initialized subset of the requested mask. An empty list queries all subsystems.
|||
export
initialized : List Subsystem -> IO Bits32
initialized systems = subsystemMask systems >>= (primIO . prim__wasInit)

||| Acquires subsystem references for an action and releases them on either returned result.
|||
export
withSDL : List Subsystem -> IO (Either SDLError a) -> IO (Either SDLError a)
withSDL systems action = do
  main <- requireMainThread "SDL_InitSubSystem"
  case main of
    Left err => pure (Left err)
    Right () => do
      version <- requireRuntime
      case version of
        Left err => pure (Left err)
        Right () => do
          flags <- subsystemMask systems
          acquired <- check "SDL_InitSubSystem" (prim__initSubSystem flags)
          case acquired of
            Left err => pure (Left err)
            Right () => do
              primIO prim__enterScope
              result <- action
              primIO (prim__quitSubSystem flags)
              primIO prim__leaveScope
              pure result

||| Performs final process shutdown. Call only after all scoped resources have closed.
|||
export
shutdown : IO (Either SDLError ())
shutdown = do
  main <- requireMainThread "SDL_Quit"
  case main of
    Left err => pure (Left err)
    Right () => do
      allowed <- primIO prim__canShutdown
      if allowed == 0
         then pure (Left (MkSDLError "SDL_Quit" "Resource scopes are still active"))
         else do
           primIO prim__quit
           pure (Right ())
