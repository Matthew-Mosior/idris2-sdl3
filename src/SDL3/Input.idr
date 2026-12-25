module SDL3.Input

import Data.Bits
import SDL3.Error
import SDL3.Events
import SDL3.Raw
import SDL3.Window
import SDL3.Internal.Video

%default total

||| Copies the logical key name using SDL's current naming conventions.
|||
export
getKeyName : Keycode -> IO (Either SDLError String)
getKeyName (MkKeycode code) = withEventsCheck "SDL_GetKeyName" $
  checkedString "SDL_GetKeyName" (prim__keyName code)

||| Copies the physical scancode name.
|||
export
getScancodeName : Scancode -> IO (Either SDLError String)
getScancodeName (MkScancode code) = withEventsCheck "SDL_GetScancodeName" $
  checkedString "SDL_GetScancodeName" (prim__scancodeName code)

||| Resolves a logical key by name. Nothing indicates an unrecognized name.
|||
export
keyFromName : String -> IO (Either SDLError (Maybe Keycode))
keyFromName name = withEventsCheck "SDL_GetKeyFromName" $ do
  code <- primIO (prim__keyFromName name)
  pure (Right (if code == 0 then Nothing else Just (MkKeycode code)))

||| Resolves a physical key by name. Nothing indicates an unrecognized name.
|||
export
scancodeFromName : String -> IO (Either SDLError (Maybe Scancode))
scancodeFromName name = withEventsCheck "SDL_GetScancodeFromName" $ do
  code <- primIO (prim__scancodeFromName name)
  pure (Right (if code == 0 then Nothing else Just (MkScancode code)))

||| Reads SDL's cached modifier state.
|||
export
getModifierState : IO (Either SDLError KeyModifiers)
getModifierState = withEventsCheck "SDL_GetModState" $
  Right . MkKeyModifiers <$> primIO prim__modifierState

||| Maps every modifier query onto the corresponding native mask.
|||
private
modifierTag : KeyModifier -> Bits32
modifierTag LeftShift = 0
modifierTag RightShift = 1
modifierTag LeftControl = 2
modifierTag RightControl = 3
modifierTag LeftAlt = 4
modifierTag RightAlt = 5
modifierTag LeftGUI = 6
modifierTag RightGUI = 7
modifierTag NumLock = 8
modifierTag CapsLock = 9
modifierTag ModeModifier = 10
modifierTag ScrollLock = 11
modifierTag AnyShift = 12
modifierTag AnyControl = 13
modifierTag AnyAlt = 14
modifierTag AnyGUI = 15

||| Tests for any bit in the given modifier's native mask.
|||
export
hasModifier : KeyModifiers -> KeyModifier -> IO Bool
hasModifier (MkKeyModifiers bits) modifier = do
  mask <- primIO (prim__modifierMask (modifierTag modifier))
  pure ((bits .&. mask) /= 0)

||| Reads one cached keyboard-state entry, validating the native array bounds.
||| Pump events first when a fresh snapshot is required.
|||
export
keyPressed : Scancode -> IO (Either SDLError Bool)
keyPressed (MkScancode code) = withEventsCheck "SDL_GetKeyboardState" $ do
  pressed <- primIO (prim__keyPressed code)
  if pressed < 0 then Left <$> failure "SDL_GetKeyboardState"
     else pure (Right (pressed /= 0))

||| Copies mouse coordinates and button flags before releasing native storage.
|||
private
mouseSnapshot : String -> Bits32 -> IO (Either SDLError MouseState)
mouseSnapshot op relative = withEventsCheck op $
  withSnapshot op (prim__mouseState relative) $ \ptr => do
    x <- primIO (prim__snapshotDouble ptr 0)
    y <- primIO (prim__snapshotDouble ptr 1)
    buttons <- primIO (prim__snapshotDouble ptr 2)
    pure (MkMouseState (MkFPoint x y) (cast (the Int64 (cast buttons))))

||| Reads cached mouse coordinates and button state.
|||
export
getMouseState : IO (Either SDLError MouseState)
getMouseState = mouseSnapshot "SDL_GetMouseState" 0

||| Reads and consumes relative mouse movement accumulated since the last call.
|||
export
getRelativeMouseState : IO (Either SDLError MouseState)
getRelativeMouseState = mouseSnapshot "SDL_GetRelativeMouseState" 1

||| Starts text input for a live window.
|||
export
startTextInput : Window -> IO (Either SDLError ())
startTextInput window = unsafeWithWindowPtr "SDL_StartTextInput" window $ \ptr =>
  check "SDL_StartTextInput" (prim__startTextInput ptr)

||| Stops text input for a live window.
|||
export
stopTextInput : Window -> IO (Either SDLError ())
stopTextInput window = unsafeWithWindowPtr "SDL_StopTextInput" window $ \ptr =>
  check "SDL_StopTextInput" (prim__stopTextInput ptr)

||| Discards the current IME composition.
|||
export
clearComposition : Window -> IO (Either SDLError ())
clearComposition window = unsafeWithWindowPtr "SDL_ClearComposition" window $ \ptr =>
  check "SDL_ClearComposition" (prim__clearComposition ptr)

||| Queries whether text input is active for a live window.
|||
export
textInputActive : Window -> IO (Either SDLError Bool)
textInputActive window = unsafeWithWindowPtr "SDL_TextInputActive" window $ \ptr =>
  Right . (/= 0) <$> primIO (prim__textInputActive ptr)

||| Sets the window-relative IME rectangle and cursor offset.
|||
export
setTextInputArea : Window -> Rect -> Int32 -> IO (Either SDLError ())
setTextInputArea window (MkRect x y w h) cursor =
  unsafeWithWindowPtr "SDL_SetTextInputArea" window $ \ptr =>
    check "SDL_SetTextInputArea" (prim__setTextInputArea ptr
      (cast x) (cast y) (cast w) (cast h) (cast cursor))
