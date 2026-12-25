module SDL3.Touch

import SDL3.Error
import SDL3.Raw
import SDL3.Events
import SDL3.Internal.Device
import SDL3.Internal.Video
import public SDL3.Device.Types

%default total

||| Lists touch devices known to SDL. Some platforms discover devices on first contact.
|||
export
getTouchDevices : IO (Either SDLError (List TouchID))
getTouchDevices = withEventsCheck "SDL_GetTouchDevices" $
  deviceList "SDL_GetTouchDevices" prim__touchDeviceList prim__touchDeviceCount prim__touchDeviceAt MkTouchID

||| Copies the device name.
|||
export
getTouchDeviceName : TouchID -> IO (Either SDLError String)
getTouchDeviceName (MkTouchID id) = withEventsCheck "SDL_GetTouchDeviceName" $
  checkedString "SDL_GetTouchDeviceName" (prim__touchDeviceName id)

||| Gets the exact native touch type code, or a structured failure.
|||
export
getTouchDeviceType : TouchID -> IO (Either SDLError Int32)
getTouchDeviceType (MkTouchID id) = withEventsCheck "SDL_GetTouchDeviceType" $
  map (map cast) (checkedInt "SDL_GetTouchDeviceType" (-1) (prim__touchDeviceType id))

||| Copies the active finger snapshot before freeing the allocation.
|||
export
getTouchFingers : TouchID -> IO (Either SDLError (List ActiveFinger))
getTouchFingers (MkTouchID id) = withEventsCheck "SDL_GetTouchFingers" $
  withSnapshot "SDL_GetTouchFingers" (prim__touchFingers id) $ \p => do
    count <- primIO (prim__touchFingerCount p)
    collect (cast count) 0 $ \i => do
      finger <- primIO (prim__touchFingerID p i)
      x <- primIO (prim__touchFingerValue p i 0)
      y <- primIO (prim__touchFingerValue p i 1)
      pressure <- primIO (prim__touchFingerValue p i 2)
      pure (MkActiveFinger (MkFingerID finger) (MkFPoint x y) pressure)

||| Recognizes mouse events synthesized from touch input.
|||
export
isTouchMouse : MouseID -> IO Bool
isTouchMouse (MkMouseID id) = (== id) <$> primIO prim__touchMouseID

||| Recognizes touch events synthesized from mouse input.
|||
export
isMouseTouch : TouchID -> IO Bool
isMouseTouch (MkTouchID id) = (== id) <$> primIO prim__mouseTouchID
