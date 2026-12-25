module SDL3.Window

import Data.Bits
import Data.List
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Display
import SDL3.Internal.Memory
import SDL3.Internal.Resource
import SDL3.Internal.Video
import public SDL3.Video.Types

%default total

||| An owned SDL window. Aliases share one runtime-checked resource slot.
|||
export
data Window : Type where
  MkWindow : Resource AnyPtr -> Window

||| Native window options and state flags.
||| Only a subset of these flags may be passed during creation.
|||
public export
data WindowFlag
  = Fullscreen
  | OpenGL
  | Occluded
  | Hidden
  | Borderless
  | Resizable
  | Minimized
  | Maximized
  | MouseGrabbed
  | InputFocus
  | MouseFocus
  | External
  | Modal
  | HighPixelDensity
  | MouseCapture
  | MouseRelativeMode
  | AlwaysOnTop
  | Utility
  | Tooltip
  | PopupMenu
  | KeyboardGrabbed
  | FillDocument
  | Vulkan
  | Metal
  | Transparent
  | NotFocusable

||| A snapshot of native window flags, preserving unknown future bits.
|||
public export
record WindowFlags where
  constructor MkWindowFlags
  bits : Bits64

||| Window creation parameters.
|||
public export
record WindowConfig where
  constructor MkWindowConfig
  title : String
  size : Size
  flags : List WindowFlag

||| Creates a default visible window configuration.
|||
public export
defaultWindowConfig : String -> Size -> WindowConfig
defaultWindowConfig title size = MkWindowConfig title size []

||| The fullscreen mode to select before requesting fullscreen.
||| Exclusive selection resolves a fresh native mode each time.
|||
public export
data FullscreenMode = DesktopFullscreen | ExclusiveFullscreen ModeRequest

||| Maps a window flag to a stable shim tag, not its native bit.
|||
private
flagTag : WindowFlag -> Bits32
flagTag Fullscreen = 0
flagTag OpenGL = 1
flagTag Occluded = 2
flagTag Hidden = 3
flagTag Borderless = 4
flagTag Resizable = 5
flagTag Minimized = 6
flagTag Maximized = 7
flagTag MouseGrabbed = 8
flagTag InputFocus = 9
flagTag MouseFocus = 10
flagTag External = 11
flagTag Modal = 12
flagTag HighPixelDensity = 13
flagTag MouseCapture = 14
flagTag MouseRelativeMode = 15
flagTag AlwaysOnTop = 16
flagTag Utility = 17
flagTag Tooltip = 18
flagTag PopupMenu = 19
flagTag KeyboardGrabbed = 20
flagTag FillDocument = 21
flagTag Vulkan = 22
flagTag Metal = 23
flagTag Transparent = 24
flagTag NotFocusable = 25

||| True when the flag is a supported top-level window creation option.
|||
private
creationFlag : WindowFlag -> Bool
creationFlag Fullscreen = True
creationFlag OpenGL = True
creationFlag Hidden = True
creationFlag Borderless = True
creationFlag Resizable = True
creationFlag Minimized = True
creationFlag Maximized = True
creationFlag MouseGrabbed = True
creationFlag HighPixelDensity = True
creationFlag AlwaysOnTop = True
creationFlag Utility = True
creationFlag Vulkan = True
creationFlag Metal = True
creationFlag Transparent = True
creationFlag NotFocusable = True
creationFlag _ = False

||| Combines the native bits for the supplied flags.
|||
export
windowFlagMask : List WindowFlag -> IO WindowFlags
windowFlagMask [] = pure (MkWindowFlags 0)
windowFlagMask (flag :: flags) = do
  value <- primIO (prim__windowFlag (flagTag flag))
  MkWindowFlags rest <- windowFlagMask flags
  pure (MkWindowFlags (value .|. rest))

||| Tests whether a flag is present in a window flag snapshot.
|||
export
hasWindowFlag : WindowFlags -> WindowFlag -> IO Bool
hasWindowFlag (MkWindowFlags bits) flag = do
  mask <- primIO (prim__windowFlag (flagTag flag))
  pure (mask /= 0 && (bits .&. mask) == mask)

||| Creates a native window while video is initialized.
|||
private
acquire : WindowConfig -> IO (Either SDLError AnyPtr)
acquire (MkWindowConfig title (MkSize w h) flags) = do
  MkWindowFlags bits <- windowFlagMask flags
  ptr <- primIO (prim__createWindow title (cast w) (cast h) bits)
  null <- primIO (prim__isNull ptr)
  if null /= 0 then Left <$> failure "SDL_CreateWindow" else pure (Right ptr)

||| Creates a top-level window for a scoped action on the main thread.
||| An independent video reference is held until the window has been destroyed.
||| Escaped aliases are invalidated even when the action returns an error.
|||
export
withWindow :
     WindowConfig
  -> (Window -> IO (Either SDLError a))
  -> IO (Either SDLError a)
withWindow config@(MkWindowConfig title size flags) action =
  if not (positiveSize size) || not (all creationFlag flags) || not (validCString title)
     then pure (Left (MkSDLError "SDL_CreateWindow" "Invalid window title, size or creation flags"))
     else withSDL [SDL3.Init.Video] $
       withResource (acquire config) (\ptr => primIO (prim__destroyWindow ptr))
                    (action . MkWindow)

||| Returns the IDs of existing windows without exposing borrowed handles.
|||
export
getWindows : IO (Either SDLError (List WindowID))
getWindows = withVideoCheck "SDL_GetWindows" $
  withSnapshot "SDL_GetWindows" prim__windowList $ \ptr => do
    count <- primIO (prim__windowListCount ptr)
    collect (cast count) 0 $ \index =>
      MkWindowID <$> primIO (prim__windowListId ptr index)

||| Returns the ID of a live window.
|||
export
getWindowID : Window -> IO (Either SDLError WindowID)
getWindowID (MkWindow resource) = useResource "SDL_GetWindowID" resource $ \ptr =>
  checkedId "SDL_GetWindowID" MkWindowID (prim__windowId ptr)

||| Returns the display associated with a live window.
|||
export
getDisplayForWindow : Window -> IO (Either SDLError DisplayID)
getDisplayForWindow (MkWindow resource) = useResource "SDL_GetDisplayForWindow" resource $ \ptr =>
  checkedId "SDL_GetDisplayForWindow" MkDisplayID (prim__windowDisplay ptr)

||| Queries the window state flags.
|||
export
getWindowFlags : Window -> IO (Either SDLError WindowFlags)
getWindowFlags (MkWindow resource) = useResource "SDL_GetWindowFlags" resource $ \ptr =>
  Right . MkWindowFlags <$> primIO (prim__windowFlags ptr)

||| Copies the current window title.
|||
export
getWindowTitle : Window -> IO (Either SDLError String)
getWindowTitle (MkWindow resource) = useResource "SDL_GetWindowTitle" resource $ \ptr =>
  checkedString "SDL_GetWindowTitle" (prim__windowTitle ptr)

||| Changes the window title.
|||
export
setWindowTitle : Window -> String -> IO (Either SDLError ())
setWindowTitle (MkWindow resource) title = useResource "SDL_SetWindowTitle" resource $ \ptr =>
  if validCString title then check "SDL_SetWindowTitle" (prim__setWindowTitle ptr title)
     else pure (Left (MkSDLError "SDL_SetWindowTitle" "Window title contains a NUL byte"))

||| Returns the logical client size in window coordinates.
|||
export
getWindowSize : Window -> IO (Either SDLError Size)
getWindowSize (MkWindow resource) = useResource "SDL_GetWindowSize" resource $ \ptr =>
  withSnapshot "SDL_GetWindowSize" (prim__windowSize ptr) readSize

||| Returns the physical client size in pixels.
|||
export
getWindowSizeInPixels : Window -> IO (Either SDLError Size)
getWindowSizeInPixels (MkWindow resource) = useResource "SDL_GetWindowSizeInPixels" resource $ \ptr =>
  withSnapshot "SDL_GetWindowSizeInPixels" (prim__windowPixelSize ptr) readSize

||| Returns the last reported desktop position.
|||
export
getWindowPosition : Window -> IO (Either SDLError Point)
getWindowPosition (MkWindow resource) = useResource "SDL_GetWindowPosition" resource $ \ptr =>
  withSnapshot "SDL_GetWindowPosition" (prim__windowPosition ptr) readPoint

||| Returns the configured minimum client size.
|||
export
getWindowMinimumSize : Window -> IO (Either SDLError Size)
getWindowMinimumSize (MkWindow resource) = useResource "SDL_GetWindowMinimumSize" resource $ \ptr =>
  withSnapshot "SDL_GetWindowMinimumSize" (prim__windowMinimumSize ptr) readSize

||| Returns the configured maximum client size.
|||
export
getWindowMaximumSize : Window -> IO (Either SDLError Size)
getWindowMaximumSize (MkWindow resource) = useResource "SDL_GetWindowMaximumSize" resource $ \ptr =>
  withSnapshot "SDL_GetWindowMaximumSize" (prim__windowMaximumSize ptr) readSize

||| Returns the client rectangle considered safe for content.
|||
export
getWindowSafeArea : Window -> IO (Either SDLError Rect)
getWindowSafeArea (MkWindow resource) = useResource "SDL_GetWindowSafeArea" resource $ \ptr =>
  withSnapshot "SDL_GetWindowSafeArea" (prim__windowSafeArea ptr) readRect

||| Requests a new logical client size.
|||
export
setWindowSize : Window -> Size -> IO (Either SDLError ())
setWindowSize (MkWindow resource) size@(MkSize w h) = useResource "SDL_SetWindowSize" resource $ \ptr =>
  if positiveSize size
     then check "SDL_SetWindowSize" (prim__setWindowSize ptr (cast w) (cast h))
     else pure (Left (MkSDLError "SDL_SetWindowSize" "Invalid dimensions"))

||| Requests a minimum size. Zero removes the relevant limit.
|||
export
setWindowMinimumSize : Window -> Size -> IO (Either SDLError ())
setWindowMinimumSize (MkWindow resource) size@(MkSize w h) = useResource "SDL_SetWindowMinimumSize" resource $ \ptr =>
  if nonnegativeSize size
     then check "SDL_SetWindowMinimumSize" (prim__setWindowMinimumSize ptr (cast w) (cast h))
     else pure (Left (MkSDLError "SDL_SetWindowMinimumSize" "Invalid dimensions"))

||| Requests a maximum size. Zero removes the relevant limit.
|||
export
setWindowMaximumSize : Window -> Size -> IO (Either SDLError ())
setWindowMaximumSize (MkWindow resource) size@(MkSize w h) = useResource "SDL_SetWindowMaximumSize" resource $ \ptr =>
  if nonnegativeSize size
     then check "SDL_SetWindowMaximumSize" (prim__setWindowMaximumSize ptr (cast w) (cast h))
     else pure (Left (MkSDLError "SDL_SetWindowMaximumSize" "Invalid dimensions"))

||| Requests a new desktop position. The window manager may deny the request.
|||
export
setWindowPosition : Window -> Point -> IO (Either SDLError ())
setWindowPosition (MkWindow resource) (MkPoint x y) =
  useResource "SDL_SetWindowPosition" resource $ \ptr =>
    check "SDL_SetWindowPosition" (prim__setWindowPosition ptr (cast x) (cast y))

||| Requests a centered desktop position.
|||
export
centerWindow : Window -> IO (Either SDLError ())
centerWindow (MkWindow resource) = useResource "SDL_SetWindowPosition" resource $ \ptr =>
  check "SDL_SetWindowPosition" (prim__centerWindow ptr)

||| Returns the four sizes of the window decorations.
|||
export
getWindowBordersSize : Window -> IO (Either SDLError WindowBorders)
getWindowBordersSize (MkWindow resource) = useResource "SDL_GetWindowBordersSize" resource $ \ptr =>
  withSnapshot "SDL_GetWindowBordersSize" (prim__windowBorders ptr) $ \snapshot => do
    (top, left) <- readPair snapshot
    bottom <- primIO (prim__snapshotInt snapshot 2)
    right <- primIO (prim__snapshotInt snapshot 3)
    pure (MkWindowBorders top left (cast bottom) (cast right))

||| Requests that a window become visible.
|||
export
showWindow : Window -> IO (Either SDLError ())
showWindow (MkWindow resource) = useResource "SDL_ShowWindow" resource $ \ptr =>
  check "SDL_ShowWindow" (prim__showWindow ptr)

||| Requests that a window be hidden.
|||
export
hideWindow : Window -> IO (Either SDLError ())
hideWindow (MkWindow resource) = useResource "SDL_HideWindow" resource $ \ptr =>
  check "SDL_HideWindow" (prim__hideWindow ptr)

||| Requests that a window be brought forward.
|||
export
raiseWindow : Window -> IO (Either SDLError ())
raiseWindow (MkWindow resource) = useResource "SDL_RaiseWindow" resource $ \ptr =>
  check "SDL_RaiseWindow" (prim__raiseWindow ptr)

||| Requests that a window be minimized.
|||
export
minimizeWindow : Window -> IO (Either SDLError ())
minimizeWindow (MkWindow resource) = useResource "SDL_MinimizeWindow" resource $ \ptr =>
  check "SDL_MinimizeWindow" (prim__minimizeWindow ptr)

||| Requests that a window be maximized.
|||
export
maximizeWindow : Window -> IO (Either SDLError ())
maximizeWindow (MkWindow resource) = useResource "SDL_MaximizeWindow" resource $ \ptr =>
  check "SDL_MaximizeWindow" (prim__maximizeWindow ptr)

||| Requests restoration of a minimized or maximized window.
|||
export
restoreWindow : Window -> IO (Either SDLError ())
restoreWindow (MkWindow resource) = useResource "SDL_RestoreWindow" resource $ \ptr =>
  check "SDL_RestoreWindow" (prim__restoreWindow ptr)

||| Waits for pending window changes when supported by the window system.
|||
export
syncWindow : Window -> IO (Either SDLError ())
syncWindow (MkWindow resource) = useResource "SDL_SyncWindow" resource $ \ptr =>
  check "SDL_SyncWindow" (prim__syncWindow ptr)

||| Requests entry to or exit from fullscreen.
|||
export
setWindowFullscreen : Window -> Bool -> IO (Either SDLError ())
setWindowFullscreen (MkWindow resource) enabled = useResource "SDL_SetWindowFullscreen" resource $ \ptr =>
  check "SDL_SetWindowFullscreen" (prim__setWindowFullscreen ptr (if enabled then 1 else 0))

||| Changes whether the window can be resized.
|||
export
setWindowResizable : Window -> Bool -> IO (Either SDLError ())
setWindowResizable (MkWindow resource) enabled = useResource "SDL_SetWindowResizable" resource $ \ptr =>
  check "SDL_SetWindowResizable" (prim__setWindowResizable ptr (if enabled then 1 else 0))

||| Changes whether window decorations are shown.
|||
export
setWindowBordered : Window -> Bool -> IO (Either SDLError ())
setWindowBordered (MkWindow resource) enabled = useResource "SDL_SetWindowBordered" resource $ \ptr =>
  check "SDL_SetWindowBordered" (prim__setWindowBordered ptr (if enabled then 1 else 0))

||| Requests that the window stay above others.
|||
export
setWindowAlwaysOnTop : Window -> Bool -> IO (Either SDLError ())
setWindowAlwaysOnTop (MkWindow resource) enabled = useResource "SDL_SetWindowAlwaysOnTop" resource $ \ptr =>
  check "SDL_SetWindowAlwaysOnTop" (prim__setWindowAlwaysOnTop ptr (if enabled then 1 else 0))

||| Changes whether a window can receive focus.
|||
export
setWindowFocusable : Window -> Bool -> IO (Either SDLError ())
setWindowFocusable (MkWindow resource) enabled = useResource "SDL_SetWindowFocusable" resource $ \ptr =>
  check "SDL_SetWindowFocusable" (prim__setWindowFocusable ptr (if enabled then 1 else 0))

||| Changes whether mouse input is confined to a window.
|||
export
setWindowMouseGrab : Window -> Bool -> IO (Either SDLError ())
setWindowMouseGrab (MkWindow resource) enabled = useResource "SDL_SetWindowMouseGrab" resource $ \ptr =>
  check "SDL_SetWindowMouseGrab" (prim__setWindowMouseGrab ptr (if enabled then 1 else 0))

||| Changes whether keyboard input is grabbed.
|||
export
setWindowKeyboardGrab : Window -> Bool -> IO (Either SDLError ())
setWindowKeyboardGrab (MkWindow resource) enabled = useResource "SDL_SetWindowKeyboardGrab" resource $ \ptr =>
  check "SDL_SetWindowKeyboardGrab" (prim__setWindowKeyboardGrab ptr (if enabled then 1 else 0))

||| Queries whether the window grabs mouse input.
|||
export
getWindowMouseGrab : Window -> IO (Either SDLError Bool)
getWindowMouseGrab (MkWindow resource) = useResource "SDL_GetWindowMouseGrab" resource $ \ptr =>
  Right . (/= 0) <$> primIO (prim__windowMouseGrab ptr)

||| Queries whether the window grabs keyboard input.
|||
export
getWindowKeyboardGrab : Window -> IO (Either SDLError Bool)
getWindowKeyboardGrab (MkWindow resource) = useResource "SDL_GetWindowKeyboardGrab" resource $ \ptr =>
  Right . (/= 0) <$> primIO (prim__windowKeyboardGrab ptr)

||| Returns the physical-pixel to logical-coordinate ratio.
|||
export
getWindowPixelDensity : Window -> IO (Either SDLError Double)
getWindowPixelDensity (MkWindow resource) = useResource "SDL_GetWindowPixelDensity" resource $ \ptr =>
  positiveDouble "SDL_GetWindowPixelDensity" (prim__windowPixelDensity ptr)

||| Returns the expected scale for content in this window.
|||
export
getWindowDisplayScale : Window -> IO (Either SDLError Double)
getWindowDisplayScale (MkWindow resource) = useResource "SDL_GetWindowDisplayScale" resource $ \ptr =>
  positiveDouble "SDL_GetWindowDisplayScale" (prim__windowDisplayScale ptr)

||| Returns the native pixel format code.
|||
export
getWindowPixelFormat : Window -> IO (Either SDLError Bits32)
getWindowPixelFormat (MkWindow resource) = useResource "SDL_GetWindowPixelFormat" resource $ \ptr =>
  checkedId "SDL_GetWindowPixelFormat" id (prim__windowPixelFormat ptr)

||| Returns the current window opacity.
|||
export
getWindowOpacity : Window -> IO (Either SDLError Double)
getWindowOpacity (MkWindow resource) = useResource "SDL_GetWindowOpacity" resource $ \ptr => do
  opacity <- primIO (prim__windowOpacity ptr)
  if opacity >= 0 then pure (Right opacity) else Left <$> failure "SDL_GetWindowOpacity"

||| Requests a window opacity between zero and one.
|||
export
setWindowOpacity : Window -> Double -> IO (Either SDLError ())
setWindowOpacity (MkWindow resource) opacity = useResource "SDL_SetWindowOpacity" resource $ \ptr =>
  if opacity >= 0 && opacity <= 1
     then check "SDL_SetWindowOpacity" (prim__setWindowOpacity ptr opacity)
     else pure (Left (MkSDLError "SDL_SetWindowOpacity" "Opacity must be between zero and one"))

||| Returns the selected exclusive mode, or Nothing for desktop mode.
|||
export
getWindowFullscreenMode : Window -> IO (Either SDLError (Maybe DisplayMode))
getWindowFullscreenMode (MkWindow resource) = useResource "SDL_GetWindowFullscreenMode" resource $ \ptr => do
  mode <- primIO (prim__windowFullscreenMode ptr)
  null <- primIO (prim__isNull mode)
  if null /= 0 then pure (Right Nothing) else Right . Just <$> decodeMode mode

||| Selects desktop fullscreen or a freshly resolved exclusive mode. Does not enter fullscreen.
|||
export
setWindowFullscreenMode : Window -> FullscreenMode -> IO (Either SDLError ())
setWindowFullscreenMode (MkWindow resource) DesktopFullscreen =
  useResource "SDL_SetWindowFullscreenMode" resource $ \ptr =>
    check "SDL_SetWindowFullscreenMode" (prim__setWindowDesktopMode ptr)
setWindowFullscreenMode (MkWindow resource) (ExclusiveFullscreen request@(MkModeRequest (MkDisplayID id) (MkSize w h) refresh dense)) =
  useResource "SDL_SetWindowFullscreenMode" resource $ \ptr =>
    if validModeRequest request
       then check "SDL_SetWindowFullscreenMode"
              (prim__setWindowClosestMode ptr id (cast w) (cast h) refresh (if dense then 1 else 0))
       else pure (Left (MkSDLError "SDL_SetWindowFullscreenMode" "Invalid size or refresh rate"))

||| Returns minimum and maximum aspect ratio constraints.
|||
export
getWindowAspectRatio : Window -> IO (Either SDLError (Double, Double))
getWindowAspectRatio (MkWindow resource) = useResource "SDL_GetWindowAspectRatio" resource $ \ptr =>
  withSnapshot "SDL_GetWindowAspectRatio" (prim__windowAspectRatio ptr) $ \snapshot => do
    minimum <- primIO (prim__snapshotDouble snapshot 0)
    maximum <- primIO (prim__snapshotDouble snapshot 1)
    pure (minimum, maximum)

||| Requests aspect ratio limits. Zero removes the relevant limit.
|||
export
setWindowAspectRatio : Window -> Double -> Double -> IO (Either SDLError ())
setWindowAspectRatio (MkWindow resource) minimum maximum =
  useResource "SDL_SetWindowAspectRatio" resource $ \ptr =>
    if minimum >= 0 && maximum >= 0 && minimum <= 1000000.0 && maximum <= 1000000.0 &&
       (maximum == 0 || minimum <= maximum)
       then check "SDL_SetWindowAspectRatio" (prim__setWindowAspectRatio ptr minimum maximum)
       else pure (Left (MkSDLError "SDL_SetWindowAspectRatio" "Invalid aspect ratio limits"))

||| Unsafe interop bridge for synchronous native operations.
||| Never retain or destroy the borrowed pointer. Prefer the managed window API.
|||
export
unsafeWithWindowPtr : String -> Window -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithWindowPtr op (MkWindow resource) = useResource op resource
