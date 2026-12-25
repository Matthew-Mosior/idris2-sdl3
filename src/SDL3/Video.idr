module SDL3.Video

import SDL3.App
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Internal.Memory
import SDL3.Internal.Video

%default total

||| The system's appearance preference.
|||
public export
data SystemTheme = ThemeUnknown | ThemeLight | ThemeDark

||| Acquires a video subsystem reference for the supplied computation.
|||
export
withVideo : IO (Either SDLError a) -> IO (Either SDLError a)
withVideo = withSDL [SDL3.Init.Video]

||| Returns the names of the video drivers compiled into SDL.
||| This query can be used before initializing the video subsystem.
|||
export
getVideoDrivers : IO (Either SDLError (List String))
getVideoDrivers = do
  main <- requireMainThread "SDL_GetNumVideoDrivers"
  case main of
    Left err => pure (Left err)
    Right () => do
      count <- primIO prim__videoDriverCount
      if count < 0
         then Left <$> failure "SDL_GetNumVideoDrivers"
         else collectChecked (cast count) 0 $ \index =>
           checkedString "SDL_GetVideoDriver" (prim__videoDriver (cast index))

||| Returns the currently initialized video driver.
||| Nothing means no driver is initialized or the copy could not be allocated.
|||
export
getCurrentVideoDriver : IO (Either SDLError (Maybe String))
getCurrentVideoDriver = do
  main <- requireMainThread "SDL_GetCurrentVideoDriver"
  case main of
    Left err => pure (Left err)
    Right () => do
      ptr <- primIO prim__currentVideoDriver
      Right <$> takeString ptr

||| Enables the system screen saver while SDL video is initialized.
|||
export
enableScreenSaver : IO (Either SDLError ())
enableScreenSaver = withVideoCheck "SDL_EnableScreenSaver" $
  check "SDL_EnableScreenSaver" prim__enableScreenSaver

||| Disables the system screen saver while SDL video is initialized.
|||
export
disableScreenSaver : IO (Either SDLError ())
disableScreenSaver = withVideoCheck "SDL_DisableScreenSaver" $
  check "SDL_DisableScreenSaver" prim__disableScreenSaver

||| Queries whether the system screen saver is enabled.
|||
export
screenSaverEnabled : IO (Either SDLError Bool)
screenSaverEnabled = withVideoCheck "SDL_ScreenSaverEnabled" $
  Right . (/= 0) <$> primIO prim__screenSaverEnabled

||| Queries the system appearance preference, if available.
|||
export
getSystemTheme : IO (Either SDLError SystemTheme)
getSystemTheme = withVideoCheck "SDL_GetSystemTheme" $ do
  tag <- primIO prim__systemTheme
  pure (Right (case tag of
    1 => ThemeLight
    2 => ThemeDark
    _ => ThemeUnknown))
