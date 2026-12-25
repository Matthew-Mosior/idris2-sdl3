module SDL3.VirtualJoystick

import Data.Vect
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Internal.Device
import SDL3.Joystick

%default total

||| A raw configurable joystick or a virtual device with all standard gamepad controls.
|||
public export
data VirtualLayout = RawControls Bits8 Bits8 Bits8 Bits8 | StandardGamepad | StandardGamepadWithTouchSensors

||| Name, USB identity and control layout for a virtual joystick.
|||
public export
record VirtualJoystickConfig where
  constructor MkVirtualJoystickConfig
  name : String
  vendor : Bits16
  product : Bits16
  layout : VirtualLayout

||| A scoped virtual device and its open joystick. No Idris callback is retained.
|||
export
data VirtualJoystick : Type where
  MkVirtualJoystick : VirtualLayout -> JoystickID -> JoystickHandle -> VirtualJoystick

||| Returns the attached instance ID, which is no longer live after the scope closes.
|||
export
virtualJoystickID : VirtualJoystick -> JoystickID
virtualJoystickID (MkVirtualJoystick _ id _) = id

||| Provides the managed joystick alias. The open handle expires at scope exit.
|||
export
virtualJoystickHandle : VirtualJoystick -> JoystickHandle
virtualJoystickHandle (MkVirtualJoystick _ _ handle) = handle

||| Attaches a virtual device, opens it, and detaches after the handle closes.
||| If an action fails, its error takes precedence over a failed detach.
|||
export
withVirtualJoystick : VirtualJoystickConfig ->
                      (VirtualJoystick -> IO (Either SDLError a)) -> IO (Either SDLError a)
withVirtualJoystick config action = withSDL (case config.layout of
  StandardGamepad => [SDL3.Init.Gamepad]
  StandardGamepadWithTouchSensors => [SDL3.Init.Gamepad]
  RawControls _ _ _ _ => [SDL3.Init.Joystick]) $ do
  let (gp, a, b, h, t) = case config.layout of
        RawControls axes buttons hats balls => (the Bits32 0, axes, buttons, hats, balls)
        StandardGamepad => (1, 0, 0, 0, 0)
        StandardGamepadWithTouchSensors => (2, 0, 0, 0, 0)
  id <- primIO (prim__attachVirtualJoystick config.name gp (cast a) (cast b) (cast h) (cast t)
    (cast config.vendor) (cast config.product))
  if id == 0 then Left <$> failure "SDL_AttachVirtualJoystick"
     else do
       result <- withJoystick (MkJoystickID id) (action . MkVirtualJoystick config.layout (MkJoystickID id))
       detached <- check "SDL_DetachVirtualJoystick" (prim__detachVirtualJoystick id)
       pure $ case result of
         Left err => Left err
         Right value => map (const value) detached

||| Sets a virtual axis. Values are applied on the next joystick update.
|||
export
setVirtualAxis : VirtualJoystick -> Nat -> Int16 -> IO (Either SDLError ())
setVirtualAxis device index value = unsafeWithJoystickPtr "SDL_SetJoystickVirtualAxis" (virtualJoystickHandle device) $ \p =>
  nativeIndex "SDL_SetJoystickVirtualAxis" index $ \i =>
    check "SDL_SetJoystickVirtualAxis" (prim__virtualJoystickAxis p i (cast value))

||| Sets a virtual button.
|||
export
setVirtualButton : VirtualJoystick -> Nat -> Bool -> IO (Either SDLError ())
setVirtualButton device index value = unsafeWithJoystickPtr "SDL_SetJoystickVirtualButton" (virtualJoystickHandle device) $ \p =>
  nativeIndex "SDL_SetJoystickVirtualButton" index $ \i =>
    check "SDL_SetJoystickVirtualButton" (prim__virtualJoystickButton p i (if value then 1 else 0))

||| Sets a virtual directional hat bitmask.
|||
export
setVirtualHat : VirtualJoystick -> Nat -> HatState -> IO (Either SDLError ())
setVirtualHat device index (MkHatState value) = unsafeWithJoystickPtr "SDL_SetJoystickVirtualHat" (virtualJoystickHandle device) $ \p =>
  nativeIndex "SDL_SetJoystickVirtualHat" index $ \i =>
    check "SDL_SetJoystickVirtualHat" (prim__virtualJoystickHat p i value)

||| Sets relative virtual trackball motion.
||| The index must refer to a trackball exposed by the opened SDL device.
||| Some SDL virtual drivers may report fewer trackballs than requested.
|||
export
setVirtualBall : VirtualJoystick -> Nat -> Int16 -> Int16 -> IO (Either SDLError ())
setVirtualBall device index x y = unsafeWithJoystickPtr "SDL_SetJoystickVirtualBall" (virtualJoystickHandle device) $ \p =>
  nativeIndex "SDL_SetJoystickVirtualBall" index $ \i =>
    check "SDL_SetJoystickVirtualBall" (prim__virtualJoystickBall p i (cast x) (cast y))

||| Sets a virtual gamepad axis via its native standardized position.
||| Triggers use the full signed joystick range, not the mapped gamepad range.
|||
export
setVirtualGamepadAxis : VirtualJoystick -> GamepadAxis -> Int16 -> IO (Either SDLError ())
setVirtualGamepadAxis (MkVirtualJoystick (RawControls _ _ _ _) _ _) _ _ =
  pure (Left (MkSDLError "virtual gamepad axis" "Not a standardized gamepad layout"))
setVirtualGamepadAxis device axis value = do
  code <- primIO (prim__gamepadAxisCode (gamepadAxisTag axis))
  setVirtualAxis device (cast code) value

||| Sets a virtual gamepad button via its standardized position.
|||
export
setVirtualGamepadButton : VirtualJoystick -> GamepadButton -> Bool -> IO (Either SDLError ())
setVirtualGamepadButton (MkVirtualJoystick (RawControls _ _ _ _) _ _) _ _ =
  pure (Left (MkSDLError "virtual gamepad button" "Not a standardized gamepad layout"))
setVirtualGamepadButton device button value = do
  code <- primIO (prim__gamepadButtonCode (gamepadButtonTag button))
  setVirtualButton device (cast code) value

||| Sets a normalized touchpad finger on the extended virtual gamepad.
|||
export
setVirtualTouchpad : VirtualJoystick -> Nat -> Nat -> TouchpadFinger -> IO (Either SDLError ())
setVirtualTouchpad device pad finger state =
  unsafeWithJoystickPtr "SDL_SetJoystickVirtualTouchpad" (virtualJoystickHandle device) $ \p =>
    nativeIndex "SDL_SetJoystickVirtualTouchpad" pad $ \i =>
      nativeIndex "SDL_SetJoystickVirtualTouchpad" finger $ \j =>
        let MkFPoint x y = state.position in
          check "SDL_SetJoystickVirtualTouchpad" (prim__virtualJoystickTouchpad p i j
            (if state.down then 1 else 0) x y state.pressure)

||| Sends exactly three floating-point sensor axes with a nanosecond timestamp.
|||
export
sendVirtualSensor : VirtualJoystick -> SensorKind -> Bits64 -> Vect 3 Double -> IO (Either SDLError ())
sendVirtualSensor device kind timestamp [x,y,z] =
  unsafeWithJoystickPtr "SDL_SendJoystickVirtualSensorData" (virtualJoystickHandle device) $ \p => do
    code <- primIO (prim__sensorTypeCode (sensorKindTag kind))
    check "SDL_SendJoystickVirtualSensorData" (prim__virtualJoystickSensor p code timestamp x y z)
