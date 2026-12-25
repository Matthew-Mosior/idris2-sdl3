module Main

import SDL3
import System

%default covering

||| Executes drawing operations until the first error.
|||
steps : List (IO (Either SDLError ())) -> IO (Either SDLError ())
steps [] = pure (Right ())
steps (action :: rest) = do
  result <- action
  case result of
    Left err => pure (Left err)
    Right () => steps rest

||| Draws a square at the most recent mouse position.
|||
draw : Renderer -> FPoint -> IO (Either SDLError ())
draw renderer (MkFPoint x y) = steps
  [ setRenderDrawColor renderer (MkColor 20 30 48 255)
  , renderClear renderer
  , setRenderDrawColor renderer (MkColor 65 190 160 255)
  , renderFillRect renderer (Just (MkFRect (x - 16) (y - 16) 32 32))
  , renderPresent renderer
  ]

||| Dispatches quit, close, Escape, resize, expose and pointer motion.
|||
handle : Renderer -> WindowID -> Keycode -> FPoint -> Event ->
         IO (Either SDLError (LoopStep FPoint ()))
handle renderer wid escape pos event =
  case (event.kind, event.payload) of
    (QuitRequested, _) => pure (Right (Stop ()))
    (WindowCloseRequested, WindowData target _ _) =>
      pure (Right (if target == wid then Stop () else Continue pos))
    (KeyDown, KeyData key) =>
      pure (Right (if key.window == Just wid && key.keycode == escape
                      then Stop () else Continue pos))
    (MouseMotion, MouseMotionData motion) =>
      if motion.window == Just wid
         then map (map (const (Continue motion.position))) (draw renderer motion.position)
         else pure (Right (Continue pos))
    (WindowExposed, WindowData target _ _) =>
      if target == wid then map (map (const (Continue pos))) (draw renderer pos)
         else pure (Right (Continue pos))
    (WindowResized, WindowData target _ _) =>
      if target == wid then map (map (const (Continue pos))) (draw renderer pos)
         else pure (Right (Continue pos))
    _ => pure (Right (Continue pos))

||| Opens an event loop inside the window and renderer scopes.
|||
demo : Window -> Renderer -> IO (Either SDLError ())
demo window renderer = do
  wid <- getWindowID window
  escape <- keyFromName "Escape"
  let pos = MkFPoint 320 180
  case (wid, escape) of
    (Right id, Right (Just key)) => do
      initial <- draw renderer pos
      case initial of
        Left err => pure (Left err)
        Right () => runEventLoop pos (handle renderer id key)
    (Left err, _) => pure (Left err)
    (_, Left err) => pure (Left err)
    _ => pure (Left (MkSDLError "demo" "Escape key unavailable"))

||| Runs the event-driven rendering example until the user requests exit.
|||
main : IO ()
main = do
  case !prepareMain of
    Left err => die (show err)
    Right () => do
      result <- withWindow
        (MkWindowConfig "SDL3 events - move mouse, Escape to quit" (MkSize 640 360) [Resizable]) $ \window =>
          withRenderer window Automatic (demo window)
      stopped <- shutdown
      case (result, stopped) of
        (Left err, _) => die (show err)
        (_, Left err) => die (show err)
        (Right (), Right ()) => pure ()
