module SDL3.Device.Types

import Data.Bits
import public SDL3.Events.Types
import SDL3.Raw

%default total

||| A native device's USB identifiers and version information, zero means unavailable.
|||
public export
record DeviceIdentity where
  constructor MkDeviceIdentity
  vendor : Bits16
  product : Bits16
  productVersion : Bits16
  firmwareVersion : Bits16

||| Native power state and an optional estimated battery percentage.
|||
public export
record DevicePower where
  constructor MkDevicePower
  state : Int32
  percent : Maybe Nat

||| Copied capability flags, not borrowed native property groups.
|||
public export
record DeviceCapabilities where
  constructor MkDeviceCapabilities
  monoLED : Bool
  rgbLED : Bool
  playerLED : Bool
  rumble : Bool
  triggerRumble : Bool

||| Decodes the five normalized capability bits.
|||
export
decodeCapabilities : Int64 -> DeviceCapabilities
decodeCapabilities n =
  let mask : Bits64 = cast n
   in MkDeviceCapabilities ((mask .&. 1) /= 0) ((mask .&. 2) /= 0)
                           ((mask .&. 4) /= 0) ((mask .&. 8) /= 0) ((mask .&. 16) /= 0)

||| Copies the native power snapshot.
|||
export
decodePower : AnyPtr -> IO DevicePower
decodePower ptr = do
  state <- primIO (prim__snapshotInt ptr 0)
  percent <- primIO (prim__snapshotInt ptr 1)
  pure (MkDevicePower (cast state)
    (if percent < 0 || percent > 100 then Nothing else Just (cast percent)))

||| Counts of available physical joystick controls.
|||
public export
record JoystickLayout where
  constructor MkJoystickLayout
  axes : Nat
  buttons : Nat
  hats : Nat
  balls : Nat

||| Raw native hat state. SDL uses a bitmask of directional flags.
|||
public export
record HatState where
  constructor MkHatState
  bits : Bits8

public export
Eq HatState where
  MkHatState a == MkHatState b = a == b

||| A native haptic instance ID, not a borrowed device pointer.
|||
public export
record HapticID where
  constructor MkHapticID
  value : Bits32

public export
Eq HapticID where
  MkHapticID a == MkHapticID b = a == b

||| Three normalized touchpad coordinates and contact state.
|||
public export
record TouchpadFinger where
  constructor MkTouchpadFinger
  down : Bool
  position : FPoint
  pressure : Double

||| A copied active finger, independent of the native touch snapshot.
|||
public export
record ActiveFinger where
  constructor MkActiveFinger
  id : FingerID
  position : FPoint
  pressure : Double

||| Portable GamepadAxis selection.
|||
public export
data GamepadAxis
  = LeftX
  | LeftY
  | RightX
  | RightY
  | LeftTrigger
  | RightTrigger

||| Maps the selection to a stable shim tag.
|||
export
gamepadAxisTag : GamepadAxis -> Bits32
gamepadAxisTag LeftX = 0
gamepadAxisTag LeftY = 1
gamepadAxisTag RightX = 2
gamepadAxisTag RightY = 3
gamepadAxisTag LeftTrigger = 4
gamepadAxisTag RightTrigger = 5

||| Portable GamepadButton selection.
|||
public export
data GamepadButton
  = South
  | East
  | West
  | North
  | BackButton
  | GuideButton
  | StartButton
  | LeftStick
  | RightStick
  | LeftShoulder
  | RightShoulder
  | DPadUp
  | DPadDown
  | DPadLeft
  | DPadRight
  | Misc1
  | RightPaddle1
  | LeftPaddle1
  | RightPaddle2
  | LeftPaddle2
  | TouchpadButton
  | Misc2
  | Misc3
  | Misc4
  | Misc5
  | Misc6

||| Maps the selection to a stable shim tag.
|||
export
gamepadButtonTag : GamepadButton -> Bits32
gamepadButtonTag South = 0
gamepadButtonTag East = 1
gamepadButtonTag West = 2
gamepadButtonTag North = 3
gamepadButtonTag BackButton = 4
gamepadButtonTag GuideButton = 5
gamepadButtonTag StartButton = 6
gamepadButtonTag LeftStick = 7
gamepadButtonTag RightStick = 8
gamepadButtonTag LeftShoulder = 9
gamepadButtonTag RightShoulder = 10
gamepadButtonTag DPadUp = 11
gamepadButtonTag DPadDown = 12
gamepadButtonTag DPadLeft = 13
gamepadButtonTag DPadRight = 14
gamepadButtonTag Misc1 = 15
gamepadButtonTag RightPaddle1 = 16
gamepadButtonTag LeftPaddle1 = 17
gamepadButtonTag RightPaddle2 = 18
gamepadButtonTag LeftPaddle2 = 19
gamepadButtonTag TouchpadButton = 20
gamepadButtonTag Misc2 = 21
gamepadButtonTag Misc3 = 22
gamepadButtonTag Misc4 = 23
gamepadButtonTag Misc5 = 24
gamepadButtonTag Misc6 = 25

||| Portable SensorKind selection.
|||
public export
data SensorKind
  = UnknownSensor
  | Accelerometer
  | Gyroscope
  | LeftAccelerometer
  | LeftGyroscope
  | RightAccelerometer
  | RightGyroscope

||| Maps the selection to a stable shim tag.
|||
export
sensorKindTag : SensorKind -> Bits32
sensorKindTag UnknownSensor = 0
sensorKindTag Accelerometer = 1
sensorKindTag Gyroscope = 2
sensorKindTag LeftAccelerometer = 3
sensorKindTag LeftGyroscope = 4
sensorKindTag RightAccelerometer = 5
sensorKindTag RightGyroscope = 6

||| Portable PenAxis selection.
|||
public export
data PenAxis
  = PenPressure
  | PenXTilt
  | PenYTilt
  | PenDistance
  | PenRotation
  | PenSlider
  | PenTangentialPressure

||| Maps the selection to a stable shim tag.
|||
export
penAxisTag : PenAxis -> Bits32
penAxisTag PenPressure = 0
penAxisTag PenXTilt = 1
penAxisTag PenYTilt = 2
penAxisTag PenDistance = 3
penAxisTag PenRotation = 4
penAxisTag PenSlider = 5
penAxisTag PenTangentialPressure = 6

||| Portable HapticFeature selection.
|||
public export
data HapticFeature
  = ConstantFeature
  | SineFeature
  | LeftRightFeature
  | TriangleFeature
  | SawtoothUpFeature
  | SawtoothDownFeature
  | RampFeature
  | SpringFeature
  | DamperFeature
  | InertiaFeature
  | FrictionFeature
  | CustomFeature
  | GainFeature
  | AutocenterFeature
  | StatusFeature
  | PauseFeature

||| Maps the selection to a stable shim tag.
|||
export
hapticFeatureTag : HapticFeature -> Bits32
hapticFeatureTag ConstantFeature = 0
hapticFeatureTag SineFeature = 1
hapticFeatureTag LeftRightFeature = 2
hapticFeatureTag TriangleFeature = 3
hapticFeatureTag SawtoothUpFeature = 4
hapticFeatureTag SawtoothDownFeature = 5
hapticFeatureTag RampFeature = 6
hapticFeatureTag SpringFeature = 7
hapticFeatureTag DamperFeature = 8
hapticFeatureTag InertiaFeature = 9
hapticFeatureTag FrictionFeature = 10
hapticFeatureTag CustomFeature = 11
hapticFeatureTag GainFeature = 12
hapticFeatureTag AutocenterFeature = 13
hapticFeatureTag StatusFeature = 14
hapticFeatureTag PauseFeature = 15

||| The standard centered, cardinal and diagonal hat positions.
|||
public export
data HatDirection = HatCentered | HatUp | HatRight | HatDown | HatLeft
                  | HatRightUp | HatRightDown | HatLeftUp | HatLeftDown

||| Resolves a portable direction through SDL's native macros.
|||
export
hatState : HatDirection -> IO HatState
hatState direction = MkHatState <$> primIO (prim__hatStateCode (tag direction))
  where
  tag : HatDirection -> Bits32
  tag HatCentered = 0
  tag HatUp = 1
  tag HatRight = 2
  tag HatDown = 3
  tag HatLeft = 4
  tag HatRightUp = 5
  tag HatRightDown = 6
  tag HatLeftUp = 7
  tag HatLeftDown = 8

||| Matches a raw native sensor code, for example from a gamepad sensor event.
|||
export
matchesSensorKind : Int32 -> SensorKind -> IO Bool
matchesSensorKind native kind =
  (== cast native) <$> primIO (prim__sensorTypeCode (sensorKindTag kind))
