module Main

import SDL3
import System

%default covering

||| Displays a window briefly and reports its logical and physical sizes.
||| The example does not implement a rendering or event loop.
|||
windowDemo : Window -> IO (Either SDLError ())
windowDemo window = do
  logical <- getWindowSize window
  pixels <- getWindowSizeInPixels window
  case (logical, pixels) of
    (Right size, Right pixels) => do
      putStrLn ("Window coordinates: " ++ show size)
      putStrLn ("Physical pixels: " ++ show pixels)
      delay 1500
      pure (Right ())
    (Left err, _) => pure (Left err)
    (_, Left err) => pure (Left err)

||| Runs the standalone window demonstration.
|||
main : IO ()
main = do
  case !prepareMain of
    Left err => die (show err)
    Right () => do
      let config = MkWindowConfig "Idris2 SDL3" (MkSize 800 600)
                                  [Resizable, HighPixelDensity]
      result <- withWindow config windowDemo
      stopped <- shutdown
      case (result, stopped) of
        (Left err, _) => die (show err)
        (_, Left err) => die (show err)
        (Right (), Right ()) => pure ()
