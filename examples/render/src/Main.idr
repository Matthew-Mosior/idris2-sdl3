module Main

import SDL3
import System

%default covering

||| Executes rendering operations in order until an error is returned.
|||
steps : List (IO (Either SDLError ())) -> IO (Either SDLError ())
steps [] = pure (Right ())
steps (action :: rest) = do
  result <- action
  case result of
    Left err => pure (Left err)
    Right () => steps rest

||| Draws a frame into a target texture and copies it to the window.
|||
drawDemo : Renderer -> IO (Either SDLError ())
drawDemo renderer =
  withTexture renderer (MkTextureConfig RGBA32 Target (MkSize 320 180)) $ \texture => do
    frame <- withRenderTarget renderer (Just texture) $
      steps [ setRenderDrawColor renderer (MkColor 20 30 48 255)
            , renderClear renderer
            , setRenderDrawColor renderer (MkColor 65 190 160 255)
            , renderFillRect renderer (Just (MkFRect 24 24 110 132))
            , setRenderDrawColor renderer (MkColor 240 160 66 255)
            , renderRects renderer [MkFRect 160 24 136 58, MkFRect 160 98 136 58]
            , renderLines renderer [MkFPoint 160 156, MkFPoint 228 98, MkFPoint 296 156]
            ]
    case frame of
      Left err => pure (Left err)
      Right () => steps
        [ setRenderDrawColor renderer (MkColor 12 16 24 255)
        , renderClear renderer
        , setTextureScaleMode texture Nearest
        , renderTextureRotated renderer texture Nothing Nothing (MkTextureTransform 0 Nothing NoFlip)
        , renderPresent renderer
        , delay 1500 >> pure (Right ())
        ]

||| Runs the renderer example. Persistent event handling arrives in Phase 2D.
|||
main : IO ()
main = do
  case !prepareMain of
    Left err => die (show err)
    Right () => do
      result <- withWindow
        (MkWindowConfig "SDL3 render demo" (MkSize 640 360) [HighPixelDensity]) $ \window =>
           withRenderer window Automatic drawDemo
      stopped <- shutdown
      case (result, stopped) of
        (Left err, _) => die (show err)
        (_, Left err) => die (show err)
        (Right (), Right ()) => pure ()
