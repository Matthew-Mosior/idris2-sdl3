module SDL3.Display

import SDL3.Error
import SDL3.Raw
import SDL3.Internal.Video
import public SDL3.Video.Types

%default total

||| The reported orientation of a display.
|||
public export
data DisplayOrientation
  = OrientationUnknown
  | Landscape
  | LandscapeFlipped
  | Portrait
  | PortraitFlipped

||| A request for the closest supported fullscreen mode.
||| A zero refresh rate asks SDL to use the desktop refresh rate.
|||
public export
record ModeRequest where
  constructor MkModeRequest
  display : DisplayID
  size : Size
  refreshRate : Double
  includeHighDensity : Bool

||| Validates the dimensions and refresh rate before selecting a mode.
|||
export
validModeRequest : ModeRequest -> Bool
validModeRequest (MkModeRequest _ size refresh _) =
  positiveSize size && refresh >= 0 && refresh <= 1000000.0

||| Returns the currently connected display identifiers.
||| The SDL-owned list allocation is freed after decoding.
|||
export
getDisplays : IO (Either SDLError (List DisplayID))
getDisplays = withVideoCheck "SDL_GetDisplays" $
  withSnapshot "SDL_GetDisplays" prim__displayList $ \ptr => do
    count <- primIO (prim__displayListCount ptr)
    collect (cast count) 0 $ \index =>
      MkDisplayID <$> primIO (prim__displayListAt ptr index)

||| Returns the primary display.
|||
export
getPrimaryDisplay : IO (Either SDLError DisplayID)
getPrimaryDisplay = withVideoCheck "SDL_GetPrimaryDisplay" $
  checkedId "SDL_GetPrimaryDisplay" MkDisplayID prim__primaryDisplay

||| Returns a copied display name.
|||
export
getDisplayName : DisplayID -> IO (Either SDLError String)
getDisplayName (MkDisplayID id) = withVideoCheck "SDL_GetDisplayName" $
  checkedString "SDL_GetDisplayName" (prim__displayName id)

||| Returns the desktop-coordinate bounds of a display.
|||
export
getDisplayBounds : DisplayID -> IO (Either SDLError Rect)
getDisplayBounds (MkDisplayID id) = withVideoCheck "SDL_GetDisplayBounds" $
  withSnapshot "SDL_GetDisplayBounds" (prim__displayBounds id) readRect

||| Returns the display bounds excluding reserved desktop areas.
|||
export
getDisplayUsableBounds : DisplayID -> IO (Either SDLError Rect)
getDisplayUsableBounds (MkDisplayID id) =
  withVideoCheck "SDL_GetDisplayUsableBounds" $
    withSnapshot "SDL_GetDisplayUsableBounds" (prim__displayUsableBounds id) readRect

||| Returns the display's expected content scale.
|||
export
getDisplayContentScale : DisplayID -> IO (Either SDLError Double)
getDisplayContentScale (MkDisplayID id) =
  withVideoCheck "SDL_GetDisplayContentScale" $
    positiveDouble "SDL_GetDisplayContentScale" (prim__displayContentScale id)

||| Returns the display containing or closest to a desktop point.
|||
export
getDisplayForPoint : Point -> IO (Either SDLError DisplayID)
getDisplayForPoint (MkPoint x y) = withVideoCheck "SDL_GetDisplayForPoint" $
  checkedId "SDL_GetDisplayForPoint" MkDisplayID (prim__displayForPoint (cast x) (cast y))

||| Returns the display most closely associated with a desktop rectangle.
|||
export
getDisplayForRect : Rect -> IO (Either SDLError DisplayID)
getDisplayForRect (MkRect x y w h) = withVideoCheck "SDL_GetDisplayForRect" $
  if positiveSize (MkSize w h)
     then checkedId "SDL_GetDisplayForRect" MkDisplayID
            (prim__displayForRect (cast x) (cast y) (cast w) (cast h))
     else pure (Left (MkSDLError "SDL_GetDisplayForRect" "Positive dimensions required"))

||| Decodes the native orientation tag, preserving unknown as unknown.
|||
private
decodeOrientation : Bits32 -> DisplayOrientation
decodeOrientation 1 = Landscape
decodeOrientation 2 = LandscapeFlipped
decodeOrientation 3 = Portrait
decodeOrientation 4 = PortraitFlipped
decodeOrientation _ = OrientationUnknown

||| Returns the current display orientation, if available.
|||
export
getCurrentDisplayOrientation : DisplayID -> IO (Either SDLError DisplayOrientation)
getCurrentDisplayOrientation (MkDisplayID id) =
  withVideoCheck "SDL_GetCurrentDisplayOrientation" $
    Right . decodeOrientation <$> primIO (prim__displayOrientation id)

||| Returns the natural orientation of the display, if available.
|||
export
getNaturalDisplayOrientation : DisplayID -> IO (Either SDLError DisplayOrientation)
getNaturalDisplayOrientation (MkDisplayID id) =
  withVideoCheck "SDL_GetNaturalDisplayOrientation" $
    Right . decodeOrientation <$> primIO (prim__naturalDisplayOrientation id)

||| Decodes a borrowed mode immediately without freeing its SDL-owned storage.
|||
private
borrowedMode : String -> PrimIO AnyPtr -> IO (Either SDLError DisplayMode)
borrowedMode op action = do
  ptr <- primIO action
  null <- primIO (prim__isNull ptr)
  if null /= 0 then Left <$> failure op else Right <$> decodeMode ptr

||| Returns the native desktop mode, even during exclusive fullscreen.
|||
export
getDesktopDisplayMode : DisplayID -> IO (Either SDLError DisplayMode)
getDesktopDisplayMode (MkDisplayID id) =
  withVideoCheck "SDL_GetDesktopDisplayMode" $
    borrowedMode "SDL_GetDesktopDisplayMode" (prim__desktopDisplayMode id)

||| Returns the display's current mode.
|||
export
getCurrentDisplayMode : DisplayID -> IO (Either SDLError DisplayMode)
getCurrentDisplayMode (MkDisplayID id) =
  withVideoCheck "SDL_GetCurrentDisplayMode" $
    borrowedMode "SDL_GetCurrentDisplayMode" (prim__currentDisplayMode id)

||| Copies the available fullscreen modes in SDL's preference order.
|||
export
getFullscreenDisplayModes : DisplayID -> IO (Either SDLError (List DisplayMode))
getFullscreenDisplayModes (MkDisplayID id) =
  withVideoCheck "SDL_GetFullscreenDisplayModes" $
    withSnapshot "SDL_GetFullscreenDisplayModes" (prim__fullscreenDisplayModes id) $ \ptr => do
      count <- primIO (prim__modeListCount ptr)
      collect (cast count) 0 $ \index => do
        mode <- primIO (prim__modeListAt ptr index)
        decodeMode mode

||| Returns a snapshot of the closest supported fullscreen mode.
|||
export
getClosestFullscreenDisplayMode : ModeRequest -> IO (Either SDLError DisplayMode)
getClosestFullscreenDisplayMode request@(MkModeRequest (MkDisplayID id) (MkSize w h) refresh dense) =
  withVideoCheck "SDL_GetClosestFullscreenDisplayMode" $
    if validModeRequest request
       then withSnapshot "SDL_GetClosestFullscreenDisplayMode"
              (prim__closestDisplayMode id (cast w) (cast h) refresh (if dense then 1 else 0))
              decodeMode
       else pure (Left (MkSDLError "SDL_GetClosestFullscreenDisplayMode" "Invalid size or refresh rate"))
