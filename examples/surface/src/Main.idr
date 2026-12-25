module Main

import SDL3
import System

%default covering

||| Executes steps sequentially until an error is returned.
|||
steps : List (IO (Either SDLError ())) -> IO (Either SDLError ())
steps [] = pure (Right ())
steps (action :: rest) = do
  result <- action
  case result of
    Left err => pure (Left err)
    Right () => steps rest

||| Composes a CPU surface, converts it, and creates a texture for display.
|||
drawDemo : Renderer -> IO (Either SDLError ())
drawDemo renderer = withSurface (MkSize 160 90) (Packed RGBA32) $ \canvas =>
  withSurface (MkSize 40 40) (Packed RGBA32) $ \tile => do
    prepared <- steps
      [ fillSurface canvas Nothing (MkColor 18 27 43 255)
      , fillSurface tile Nothing (MkColor 50 180 158 255)
      , fillSurface tile (Just (MkRect 8 8 24 24)) (MkColor 245 184 76 255)
      , setSurfaceBlendMode tile BlendNone
      , blitSurface tile Nothing canvas (MkPoint 12 25)
      , blitSurfaceScaled tile Nothing canvas (Just (MkRect 68 15 60 60)) Nearest
      ]
    case prepared of
      Left err => pure (Left err)
      Right () => withConvertedSurface canvas (Packed BGRA32) $ \converted =>
        withTextureFromSurface renderer converted $ \texture =>
          steps [ setRenderDrawColor renderer (MkColor 0 0 0 255)
                , renderClear renderer
                , setTextureScaleMode texture Nearest
                , renderTexture renderer texture Nothing Nothing
                , renderPresent renderer
                , delay 1500 >> pure (Right ())
                ]

||| Runs the surface composition demonstration.
|||
main : IO ()
main = do
  case !prepareMain of
    Left err => die (show err)
    Right () => do
      result <- withWindow (MkWindowConfig "SDL3 surface demo" (MkSize 640 360) [HighPixelDensity]) $ \window =>
        withRenderer window Automatic drawDemo
      stopped <- shutdown
      case (result, stopped) of
        (Left err, _) => die (show err)
        (_, Left err) => die (show err)
        (Right (), Right ()) => pure ()
