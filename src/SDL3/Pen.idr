module SDL3.Pen

import SDL3.Error
import SDL3.Raw
import SDL3.Events
import SDL3.Internal.Device
import public SDL3.Device.Types

%default total

||| Gets the native pen device type. Unknown is a valid platform response.
|||
export
getPenDeviceType : PenID -> IO (Either SDLError Int32)
getPenDeviceType (MkPenID id) = withEventsCheck "SDL_GetPenDeviceType" $
  map (map cast) (checkedInt "SDL_GetPenDeviceType" (-1) (prim__penDeviceType id))

||| Matches an event axis against a portable pen axis selection.
|||
export
matchesPenAxis : Bits32 -> PenAxis -> IO Bool
matchesPenAxis native axis = do
  code <- primIO (prim__penAxisCode (penAxisTag axis))
  pure (native == cast code)

||| Recognizes mouse events synthesized from a pen.
|||
export
isPenMouse : MouseID -> IO Bool
isPenMouse (MkMouseID id) = (== id) <$> primIO prim__penMouseID

||| Recognizes touch events synthesized from a pen.
|||
export
isPenTouch : TouchID -> IO Bool
isPenTouch (MkTouchID id) = (== id) <$> primIO prim__penTouchID
