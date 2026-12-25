module SDL3.Gamepad

import Data.Vect
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Internal.Resource
import SDL3.Internal.Device
import SDL3.Internal.Video
import public SDL3.Device.Types

%default total

||| An opened, main-thread-confined gamepad. Copies share the closed state.
|||
export
data GamepadHandle : Type where
  MkGamepadHandle : Resource AnyPtr -> GamepadHandle

||| Requires the initialized gamepad subsystem.
|||
private
gamepadCheck : String -> IO (Either SDLError a) -> IO (Either SDLError a)
gamepadCheck = withDeviceCheck SDL3.Init.Gamepad

||| Opens a device for an action, closing it before releasing the subsystem.
|||
export
withGamepad : JoystickID -> (GamepadHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGamepad (MkJoystickID id) action = withSDL [SDL3.Init.Gamepad] $
  withResource (openNative "SDL_OpenGamepad" (prim__openGamepad id))
    (primIO . prim__closeGamepad) (action . MkGamepadHandle)

||| Synchronous unsafe interop. Never retain or close the borrowed pointer.
|||
export
unsafeWithGamepadPtr : String -> GamepadHandle -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGamepadPtr op (MkGamepadHandle resource) = useResource op resource

||| Lists current gamepad instance IDs.
|||
export
getGamepads : IO (Either SDLError (List JoystickID))
getGamepads = gamepadCheck "SDL_GetGamepads" $
  deviceList "SDL_GetGamepads" prim__gamepadDeviceList prim__gamepadDeviceCount
    prim__gamepadDeviceAt (MkJoystickID . cast)

||| Copies a device name without opening it.
|||
export
getGamepadNameForID : JoystickID -> IO (Either SDLError String)
getGamepadNameForID (MkJoystickID id) = gamepadCheck "SDL_GetGamepadNameForID" $
  checkedString "SDL_GetGamepadNameForID" (prim__gamepadNameForID id)

||| Reads the instance ID.
|||
export
getGamepadID : GamepadHandle -> IO (Either SDLError JoystickID)
getGamepadID device = unsafeWithGamepadPtr "getGamepadID" device $ \p =>
  checkedId "SDL_GetGamepadID" MkJoystickID (prim__gamepadID p)

||| Copies the name string or reports unavailability.
|||
export
getGamepadName : GamepadHandle -> IO (Either SDLError String)
getGamepadName device = unsafeWithGamepadPtr "getGamepadName" device $ \p =>
  checkedString "SDL_GetGamepadName" (prim__gamepadName p)

||| Copies the path string or reports unavailability.
|||
export
getGamepadPath : GamepadHandle -> IO (Either SDLError String)
getGamepadPath device = unsafeWithGamepadPtr "getGamepadPath" device $ \p =>
  checkedString "SDL_GetGamepadPath" (prim__gamepadPath p)

||| Copies the serial string or reports unavailability.
|||
export
getGamepadSerial : GamepadHandle -> IO (Either SDLError String)
getGamepadSerial device = unsafeWithGamepadPtr "getGamepadSerial" device $ \p =>
  checkedString "SDL_GetGamepadSerial" (prim__gamepadSerial p)

||| Copies the mapping string or reports unavailability.
|||
export
getGamepadMapping : GamepadHandle -> IO (Either SDLError String)
getGamepadMapping device = unsafeWithGamepadPtr "getGamepadMapping" device $ \p =>
  checkedString "SDL_GetGamepadMapping" (prim__gamepadMapping p)

||| Checks whether the device is still connected.
|||
export
gamepadConnected : GamepadHandle -> IO (Either SDLError Bool)
gamepadConnected device = unsafeWithGamepadPtr "gamepadConnected" device $ \p =>
  boolQuery (prim__gamepadConnected p)

||| Reads the native device type code.
|||
export
getGamepadType : GamepadHandle -> IO (Either SDLError Int32)
getGamepadType device = unsafeWithGamepadPtr "getGamepadType" device $ \p =>
  Right . cast <$> primIO (prim__gamepadType p)

||| Copies USB identity and version values.
|||
export
getGamepadIdentity : GamepadHandle -> IO (Either SDLError DeviceIdentity)
getGamepadIdentity device = unsafeWithGamepadPtr "getGamepadIdentity" device $ \p =>
  Right <$> (MkDeviceIdentity <$> (cast <$> primIO (prim__gamepadVendor p))
    <*> (cast <$> primIO (prim__gamepadProduct p)) <*> (cast <$> primIO (prim__gamepadProductVersion p))
    <*> (cast <$> primIO (prim__gamepadFirmwareVersion p)))

||| Reads an optional player index.
|||
export
getGamepadPlayerIndex : GamepadHandle -> IO (Either SDLError (Maybe Nat))
getGamepadPlayerIndex device = unsafeWithGamepadPtr "getGamepadPlayerIndex" device $ \p =>
  do
    index <- primIO (prim__gamepadPlayerIndex p)
    pure (Right (if index < 0 then Nothing else Just (cast index)))

||| Sets or clears a player index.
|||
export
setGamepadPlayerIndex : GamepadHandle -> Maybe Nat -> IO (Either SDLError ())
setGamepadPlayerIndex device index = unsafeWithGamepadPtr "setGamepadPlayerIndex" device $ \p =>
  case playerValue index of
    Left err => pure (Left err)
    Right value => check "SDL_SetGamepadPlayerIndex" (prim__setGamepadPlayerIndex p value)

||| Copies battery information.
|||
export
getGamepadPower : GamepadHandle -> IO (Either SDLError DevicePower)
getGamepadPower device = unsafeWithGamepadPtr "getGamepadPower" device $ \p =>
  withSnapshot "SDL_GetGamepadPowerInfo" (prim__gamepadPower p) decodePower

||| Copies LED and rumble capability flags.
|||
export
getGamepadCapabilities : GamepadHandle -> IO (Either SDLError DeviceCapabilities)
getGamepadCapabilities device = unsafeWithGamepadPtr "getGamepadCapabilities" device $ \p =>
  map (map decodeCapabilities) (checkedInt "SDL_GetGamepadProperties" (-1) (prim__gamepadCapabilities p))

||| Starts or stops rumble with native 16-bit amplitudes.
|||
export
gamepadRumble : GamepadHandle -> Bits16 -> Bits16 -> Bits32 -> IO (Either SDLError ())
gamepadRumble device low high ms = unsafeWithGamepadPtr "gamepadRumble" device $ \p =>
  check "SDL_RumbleGamepad" (prim__gamepadRumble p (cast low) (cast high) ms)

||| Starts or stops rumble with native 16-bit amplitudes.
|||
export
gamepadRumbleTriggers : GamepadHandle -> Bits16 -> Bits16 -> Bits32 -> IO (Either SDLError ())
gamepadRumbleTriggers device low high ms = unsafeWithGamepadPtr "gamepadRumbleTriggers" device $ \p =>
  check "SDL_RumbleGamepad" (prim__gamepadRumbleTriggers p (cast low) (cast high) ms)

||| Sets a controller LED color.
|||
export
setGamepadLED : GamepadHandle -> Bits8 -> Bits8 -> Bits8 -> IO (Either SDLError ())
setGamepadLED device r g b = unsafeWithGamepadPtr "setGamepadLED" device $ \p =>
  check "SDL_SetGamepadLED" (prim__gamepadLED p r g b)

||| Queries whether device events are enabled.
|||
export
gamepadEventsEnabled : IO (Either SDLError Bool)
gamepadEventsEnabled = gamepadCheck "SDL_GamepadEventsEnabled" $ boolQuery prim__gamepadEventsEnabled

||| Controls device event generation.
|||
export
setGamepadEventsEnabled : Bool -> IO (Either SDLError ())
setGamepadEventsEnabled enabled = gamepadCheck "SDL_SetGamepadEventsEnabled" $ do
  primIO (prim__setGamepadEventsEnabled (if enabled then 1 else 0))
  pure (Right ())

||| Updates cached device state.
|||
export
updateGamepads : IO (Either SDLError ())
updateGamepads = gamepadCheck "SDL_UpdateGamepads" $ do
  primIO prim__updateGamepads
  pure (Right ())

||| Tests whether a joystick has a gamepad mapping.
|||
export
isGamepad : JoystickID -> IO (Either SDLError Bool)
isGamepad (MkJoystickID id) = gamepadCheck "SDL_IsGamepad" $ boolQuery (prim__isGamepad id)

||| Checks for a mapped axis.
|||
export
gamepadHasAxis : GamepadHandle -> GamepadAxis -> IO (Either SDLError Bool)
gamepadHasAxis device value = unsafeWithGamepadPtr "gamepadHasAxis" device $ \p =>
  do
    code <- primIO (prim__gamepadAxisCode (gamepadAxisTag value))
    boolQuery (prim__gamepadHasAxis p code)

||| Reads a standardized axis.
|||
export
getGamepadAxis : GamepadHandle -> GamepadAxis -> IO (Either SDLError Int16)
getGamepadAxis device value = unsafeWithGamepadPtr "getGamepadAxis" device $ \p =>
  do
    code <- primIO (prim__gamepadAxisCode (gamepadAxisTag value))
    map (map cast) (checkedInt "SDL_GetGamepadAxis" (65536) (prim__gamepadAxis p code))

||| Checks for a mapped button.
|||
export
gamepadHasButton : GamepadHandle -> GamepadButton -> IO (Either SDLError Bool)
gamepadHasButton device value = unsafeWithGamepadPtr "gamepadHasButton" device $ \p =>
  do
    code <- primIO (prim__gamepadButtonCode (gamepadButtonTag value))
    boolQuery (prim__gamepadHasButton p code)

||| Reads a standardized button.
|||
export
getGamepadButton : GamepadHandle -> GamepadButton -> IO (Either SDLError Bool)
getGamepadButton device value = unsafeWithGamepadPtr "getGamepadButton" device $ \p =>
  do
    code <- primIO (prim__gamepadButtonCode (gamepadButtonTag value))
    map (map (/= 0)) (checkedInt "SDL_GetGamepadButton" (-1) (prim__gamepadButton p code))

||| Adds a mapping, returning True if new or False if replaced.
|||
export
addGamepadMapping : String -> IO (Either SDLError Bool)
addGamepadMapping mapping = gamepadCheck "SDL_AddGamepadMapping" $
  map (map (== 1)) (checkedInt "SDL_AddGamepadMapping" (-1) (prim__addGamepadMapping mapping))

||| Sets an instance mapping.
|||
export
setGamepadMapping : JoystickID -> String -> IO (Either SDLError ())
setGamepadMapping (MkJoystickID id) mapping = gamepadCheck "SDL_SetGamepadMapping" $
  check "SDL_SetGamepadMapping" (prim__setGamepadMapping id mapping)

||| Returns the number of touchpads.
|||
export
getGamepadNumTouchpads : GamepadHandle -> IO (Either SDLError Nat)
getGamepadNumTouchpads device = unsafeWithGamepadPtr "getGamepadNumTouchpads" device $ \p =>
  checkedCount "SDL_GetNumGamepadTouchpads" (prim__gamepadNumTouchpads p)

||| Returns the finger slots for a touchpad.
|||
export
getGamepadNumTouchpadFingers : GamepadHandle -> Nat -> IO (Either SDLError Nat)
getGamepadNumTouchpadFingers device pad = unsafeWithGamepadPtr "getGamepadNumTouchpadFingers" device $ \p =>
  nativeIndex "SDL_GetNumGamepadTouchpadFingers" pad $ \i =>
    checkedCount "SDL_GetNumGamepadTouchpadFingers" (prim__gamepadNumTouchpadFingers p i)

||| Copies a touchpad finger state.
|||
export
getGamepadTouchpadFinger : GamepadHandle -> Nat -> Nat -> IO (Either SDLError TouchpadFinger)
getGamepadTouchpadFinger device pad finger = unsafeWithGamepadPtr "getGamepadTouchpadFinger" device $ \p =>
  nativeIndex "SDL_GetGamepadTouchpadFinger" pad $ \i =>
    nativeIndex "SDL_GetGamepadTouchpadFinger" finger $ \j =>
      withSnapshot "SDL_GetGamepadTouchpadFinger" (prim__gamepadTouchpadFinger p i j) $ \s => do
        down <- primIO (prim__snapshotDouble s 0)
        x <- primIO (prim__snapshotDouble s 1)
        y <- primIO (prim__snapshotDouble s 2)
        pressure <- primIO (prim__snapshotDouble s 3)
        pure (MkTouchpadFinger (down /= 0) (MkFPoint x y) pressure)

||| Checks for a sensor.
|||
export
gamepadHasSensor : GamepadHandle -> SensorKind -> IO (Either SDLError Bool)
gamepadHasSensor device kind = unsafeWithGamepadPtr "gamepadHasSensor" device $ \p =>
  do
    code <- primIO (prim__sensorTypeCode (sensorKindTag kind))
    boolQuery (prim__gamepadHasSensor p code)

||| Checks whether a sensor is enabled.
|||
export
gamepadSensorEnabled : GamepadHandle -> SensorKind -> IO (Either SDLError Bool)
gamepadSensorEnabled device kind = unsafeWithGamepadPtr "gamepadSensorEnabled" device $ \p =>
  do
    code <- primIO (prim__sensorTypeCode (sensorKindTag kind))
    boolQuery (prim__gamepadSensorEnabled p code)

||| Enables or disables a sensor.
|||
export
setGamepadSensorEnabled : GamepadHandle -> SensorKind -> Bool -> IO (Either SDLError ())
setGamepadSensorEnabled device kind enabled = unsafeWithGamepadPtr "setGamepadSensorEnabled" device $ \p =>
  do
    code <- primIO (prim__sensorTypeCode (sensorKindTag kind))
    check "SDL_SetGamepadSensorEnabled" (prim__gamepadSetSensorEnabled p code (if enabled then 1 else 0))

||| Reads the sensor data rate, zero if unavailable.
|||
export
getGamepadSensorRate : GamepadHandle -> SensorKind -> IO (Either SDLError Double)
getGamepadSensorRate device kind = unsafeWithGamepadPtr "getGamepadSensorRate" device $ \p =>
  do
    code <- primIO (prim__sensorTypeCode (sensorKindTag kind))
    Right <$> primIO (prim__gamepadSensorRate p code)

||| Copies a bounded sensor sample.
|||
export
getGamepadSensorSample : GamepadHandle -> SensorKind -> (count : Nat) -> IO (Either SDLError (Vect count Double))
getGamepadSensorSample device kind count = unsafeWithGamepadPtr "getGamepadSensorSample" device $ \p =>
  if count == 0 || count > 16 then pure (Left (MkSDLError "sensor sample" "Count must be 1 to 16"))
     else do
       code <- primIO (prim__sensorTypeCode (sensorKindTag kind))
       withSnapshot "SDL_GetGamepadSensorData" (prim__gamepadSensorSample p code (cast count)) $ \s =>
         readSamples count 0 s

||| Matches the native axis code in an event against a standardized axis selection.
|||
export
matchesGamepadAxis : Bits8 -> GamepadAxis -> IO Bool
matchesGamepadAxis native axis =
  (== cast native) <$> primIO (prim__gamepadAxisCode (gamepadAxisTag axis))

||| Matches the native button code in an event against a standardized selection.
|||
export
matchesGamepadButton : Bits8 -> GamepadButton -> IO Bool
matchesGamepadButton native button =
  (== cast native) <$> primIO (prim__gamepadButtonCode (gamepadButtonTag button))
