module SDL3.Joystick

import Data.Fin
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Internal.Resource
import SDL3.Internal.Device
import SDL3.Internal.Video
import public SDL3.Device.Types

%default total

||| An opened, main-thread-confined joystick. Copies share the closed state.
|||
export
data JoystickHandle : Type where
  MkJoystickHandle : Resource AnyPtr -> JoystickHandle

||| Requires the initialized joystick subsystem.
|||
private
joystickCheck : String -> IO (Either SDLError a) -> IO (Either SDLError a)
joystickCheck = withDeviceCheck SDL3.Init.Joystick

||| Opens a device for an action, closing it before releasing the subsystem.
|||
export
withJoystick : JoystickID -> (JoystickHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withJoystick (MkJoystickID id) action = withSDL [SDL3.Init.Joystick] $
  withResource (openNative "SDL_OpenJoystick" (prim__openJoystick id))
    (primIO . prim__closeJoystick) (action . MkJoystickHandle)

||| Synchronous unsafe interop. Never retain or close the borrowed pointer.
|||
export
unsafeWithJoystickPtr : String -> JoystickHandle -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithJoystickPtr op (MkJoystickHandle resource) = useResource op resource

||| Lists current joystick instance IDs.
|||
export
getJoysticks : IO (Either SDLError (List JoystickID))
getJoysticks = joystickCheck "SDL_GetJoysticks" $
  deviceList "SDL_GetJoysticks" prim__joystickDeviceList prim__joystickDeviceCount
    prim__joystickDeviceAt (MkJoystickID . cast)

||| Copies a device name without opening it.
|||
export
getJoystickNameForID : JoystickID -> IO (Either SDLError String)
getJoystickNameForID (MkJoystickID id) = joystickCheck "SDL_GetJoystickNameForID" $
  checkedString "SDL_GetJoystickNameForID" (prim__joystickNameForID id)

||| Reads the instance ID.
|||
export
getJoystickID : JoystickHandle -> IO (Either SDLError JoystickID)
getJoystickID device = unsafeWithJoystickPtr "getJoystickID" device $ \p =>
  checkedId "SDL_GetJoystickID" MkJoystickID (prim__joystickID p)

||| Copies the name string or reports unavailability.
|||
export
getJoystickName : JoystickHandle -> IO (Either SDLError String)
getJoystickName device = unsafeWithJoystickPtr "getJoystickName" device $ \p =>
  checkedString "SDL_GetJoystickName" (prim__joystickName p)

||| Copies the path string or reports unavailability.
|||
export
getJoystickPath : JoystickHandle -> IO (Either SDLError String)
getJoystickPath device = unsafeWithJoystickPtr "getJoystickPath" device $ \p =>
  checkedString "SDL_GetJoystickPath" (prim__joystickPath p)

||| Copies the serial string or reports unavailability.
|||
export
getJoystickSerial : JoystickHandle -> IO (Either SDLError String)
getJoystickSerial device = unsafeWithJoystickPtr "getJoystickSerial" device $ \p =>
  checkedString "SDL_GetJoystickSerial" (prim__joystickSerial p)

||| Copies the guid string or reports unavailability.
|||
export
getJoystickGUID : JoystickHandle -> IO (Either SDLError String)
getJoystickGUID device = unsafeWithJoystickPtr "getJoystickGUID" device $ \p =>
  checkedString "SDL_GetJoystickGUID" (prim__joystickGUID p)

||| Checks whether the device is still connected.
|||
export
joystickConnected : JoystickHandle -> IO (Either SDLError Bool)
joystickConnected device = unsafeWithJoystickPtr "joystickConnected" device $ \p =>
  boolQuery (prim__joystickConnected p)

||| Reads the native device type code.
|||
export
getJoystickType : JoystickHandle -> IO (Either SDLError Int32)
getJoystickType device = unsafeWithJoystickPtr "getJoystickType" device $ \p =>
  Right . cast <$> primIO (prim__joystickType p)

||| Copies USB identity and version values.
|||
export
getJoystickIdentity : JoystickHandle -> IO (Either SDLError DeviceIdentity)
getJoystickIdentity device = unsafeWithJoystickPtr "getJoystickIdentity" device $ \p =>
  Right <$> (MkDeviceIdentity <$> (cast <$> primIO (prim__joystickVendor p))
    <*> (cast <$> primIO (prim__joystickProduct p)) <*> (cast <$> primIO (prim__joystickProductVersion p))
    <*> (cast <$> primIO (prim__joystickFirmwareVersion p)))

||| Reads an optional player index.
|||
export
getJoystickPlayerIndex : JoystickHandle -> IO (Either SDLError (Maybe Nat))
getJoystickPlayerIndex device = unsafeWithJoystickPtr "getJoystickPlayerIndex" device $ \p =>
  do
    index <- primIO (prim__joystickPlayerIndex p)
    pure (Right (if index < 0 then Nothing else Just (cast index)))

||| Sets or clears a player index.
|||
export
setJoystickPlayerIndex : JoystickHandle -> Maybe Nat -> IO (Either SDLError ())
setJoystickPlayerIndex device index = unsafeWithJoystickPtr "setJoystickPlayerIndex" device $ \p =>
  case playerValue index of
    Left err => pure (Left err)
    Right value => check "SDL_SetJoystickPlayerIndex" (prim__setJoystickPlayerIndex p value)

||| Copies battery information.
|||
export
getJoystickPower : JoystickHandle -> IO (Either SDLError DevicePower)
getJoystickPower device = unsafeWithJoystickPtr "getJoystickPower" device $ \p =>
  withSnapshot "SDL_GetJoystickPowerInfo" (prim__joystickPower p) decodePower

||| Copies LED and rumble capability flags.
|||
export
getJoystickCapabilities : JoystickHandle -> IO (Either SDLError DeviceCapabilities)
getJoystickCapabilities device = unsafeWithJoystickPtr "getJoystickCapabilities" device $ \p =>
  map (map decodeCapabilities) (checkedInt "SDL_GetJoystickProperties" (-1) (prim__joystickCapabilities p))

||| Starts or stops rumble with native 16-bit amplitudes.
|||
export
joystickRumble : JoystickHandle -> Bits16 -> Bits16 -> Bits32 -> IO (Either SDLError ())
joystickRumble device low high ms = unsafeWithJoystickPtr "joystickRumble" device $ \p =>
  check "SDL_RumbleJoystick" (prim__joystickRumble p (cast low) (cast high) ms)

||| Starts or stops rumble with native 16-bit amplitudes.
|||
export
joystickRumbleTriggers : JoystickHandle -> Bits16 -> Bits16 -> Bits32 -> IO (Either SDLError ())
joystickRumbleTriggers device low high ms = unsafeWithJoystickPtr "joystickRumbleTriggers" device $ \p =>
  check "SDL_RumbleJoystick" (prim__joystickRumbleTriggers p (cast low) (cast high) ms)

||| Sets a controller LED color.
|||
export
setJoystickLED : JoystickHandle -> Bits8 -> Bits8 -> Bits8 -> IO (Either SDLError ())
setJoystickLED device r g b = unsafeWithJoystickPtr "setJoystickLED" device $ \p =>
  check "SDL_SetJoystickLED" (prim__joystickLED p r g b)

||| Queries whether device events are enabled.
|||
export
joystickEventsEnabled : IO (Either SDLError Bool)
joystickEventsEnabled = joystickCheck "SDL_JoystickEventsEnabled" $ boolQuery prim__joystickEventsEnabled

||| Controls device event generation.
|||
export
setJoystickEventsEnabled : Bool -> IO (Either SDLError ())
setJoystickEventsEnabled enabled = joystickCheck "SDL_SetJoystickEventsEnabled" $ do
  primIO (prim__setJoystickEventsEnabled (if enabled then 1 else 0))
  pure (Right ())

||| Updates cached device state.
|||
export
updateJoysticks : IO (Either SDLError ())
updateJoysticks = joystickCheck "SDL_UpdateJoysticks" $ do
  primIO prim__updateJoysticks
  pure (Right ())

||| Reads a validated joystick axis index.
|||
export
getJoystickAxis : JoystickHandle -> Nat -> IO (Either SDLError Int16)
getJoystickAxis device index = unsafeWithJoystickPtr "getJoystickAxis" device $ \p =>
  nativeIndex "SDL_GetJoystickAxis" index $ \i =>
    map (map cast) (checkedInt "SDL_GetJoystickAxis" (65536) (prim__joystickAxis p i))

||| Reads a validated joystick button index.
|||
export
getJoystickButton : JoystickHandle -> Nat -> IO (Either SDLError Bool)
getJoystickButton device index = unsafeWithJoystickPtr "getJoystickButton" device $ \p =>
  nativeIndex "SDL_GetJoystickButton" index $ \i =>
    map (map (/= 0)) (checkedInt "SDL_GetJoystickButton" (-1) (prim__joystickButton p i))

||| Reads a validated joystick hat index.
|||
export
getJoystickHat : JoystickHandle -> Nat -> IO (Either SDLError HatState)
getJoystickHat device index = unsafeWithJoystickPtr "getJoystickHat" device $ \p =>
  nativeIndex "SDL_GetJoystickHat" index $ \i =>
    map (map (MkHatState . cast)) (checkedInt "SDL_GetJoystickHat" (-1) (prim__joystickHat p i))

||| Returns the number of joystick axes.
|||
export
getJoystickNumAxes : JoystickHandle -> IO (Either SDLError Nat)
getJoystickNumAxes device = unsafeWithJoystickPtr "getJoystickNumAxes" device $ \p =>
  checkedCount "SDL_GetNumJoystickAxes" (prim__joystickNumAxes p)

||| Returns the number of joystick buttons.
|||
export
getJoystickNumButtons : JoystickHandle -> IO (Either SDLError Nat)
getJoystickNumButtons device = unsafeWithJoystickPtr "getJoystickNumButtons" device $ \p =>
  checkedCount "SDL_GetNumJoystickButtons" (prim__joystickNumButtons p)

||| Returns the number of joystick hats.
|||
export
getJoystickNumHats : JoystickHandle -> IO (Either SDLError Nat)
getJoystickNumHats device = unsafeWithJoystickPtr "getJoystickNumHats" device $ \p =>
  checkedCount "SDL_GetNumJoystickHats" (prim__joystickNumHats p)

||| Returns the number of joystick balls.
|||
export
getJoystickNumBalls : JoystickHandle -> IO (Either SDLError Nat)
getJoystickNumBalls device = unsafeWithJoystickPtr "getJoystickNumBalls" device $ \p =>
  checkedCount "SDL_GetNumJoystickBalls" (prim__joystickNumBalls p)

||| Reads and consumes relative trackball movement.
|||
export
getJoystickBall : JoystickHandle -> Nat -> IO (Either SDLError Point)
getJoystickBall device index = unsafeWithJoystickPtr "getJoystickBall" device $ \p =>
  nativeIndex "SDL_GetJoystickBall" index $ \i =>
    withSnapshot "SDL_GetJoystickBall" (prim__joystickBall p i) readPoint

||| Tests whether a joystick is virtual.
|||
export
isJoystickVirtual : JoystickID -> IO (Either SDLError Bool)
isJoystickVirtual (MkJoystickID id) = joystickCheck "SDL_IsJoystickVirtual" $ boolQuery (prim__isJoystickVirtual id)

||| Reads a proof-bounded axis index, also rechecking the live device.
|||
export
readJoystickAxis : JoystickHandle -> Fin n -> IO (Either SDLError Int16)
readJoystickAxis device index = getJoystickAxis device (finToNat index)

||| Reads a proof-bounded button index, also rechecking the live device.
|||
export
readJoystickButton : JoystickHandle -> Fin n -> IO (Either SDLError Bool)
readJoystickButton device index = getJoystickButton device (finToNat index)

||| Reads a proof-bounded hat index, also rechecking the live device.
|||
export
readJoystickHat : JoystickHandle -> Fin n -> IO (Either SDLError HatState)
readJoystickHat device index = getJoystickHat device (finToNat index)

||| Reads a proof-bounded ball index, also rechecking the live device.
|||
export
readJoystickBall : JoystickHandle -> Fin n -> IO (Either SDLError Point)
readJoystickBall device index = getJoystickBall device (finToNat index)

||| Copies the counts of all physical joystick controls.
|||
export
getJoystickLayout : JoystickHandle -> IO (Either SDLError JoystickLayout)
getJoystickLayout device = do
  axes <- getJoystickNumAxes device
  buttons <- getJoystickNumButtons device
  hats <- getJoystickNumHats device
  balls <- getJoystickNumBalls device
  pure (MkJoystickLayout <$> axes <*> buttons <*> hats <*> balls)
