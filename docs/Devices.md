# Extended input and device management

The SDL3 umbrella module re-exports the managed joystick, gamepad,
touch, pen, haptic, sensor and virtual joystick APIs. The SDL 3.4.0
minimum version is unchanged.

## Joysticks and gamepads

Use `withSDL [Joystick]` or `withSDL [Gamepad]` to enumerate device
instance IDs. Gamepad initialization includes the joystick subsystem.
`withJoystick` and `withGamepad` open a device for a synchronous action
and close the native reference before releasing their own subsystem
reference. Device hotplug may invalidate IDs and disconnect already
opened devices. All managed device operations run on the main thread.

| Joystick API | Gamepad API |
| --- | --- |
| `getJoysticks` | `getGamepads`, `isGamepad` |
| `withJoystick` | `withGamepad` |
| `joystickConnected` | `gamepadConnected` |
| `getJoystickLayout` | `gamepadHasAxis`, `gamepadHasButton` |
| `getJoystickAxis`, `getJoystickButton` | `getGamepadAxis`, `getGamepadButton` |
| `getJoystickHat`, `getJoystickBall` | `getGamepadNumTouchpads`, `getGamepadTouchpadFinger` |
| `getJoystickIdentity`, `getJoystickGUID` | `getGamepadIdentity`, `getGamepadMapping` |
| `getJoystickPower`, `getJoystickCapabilities` | `getGamepadPower`, `getGamepadCapabilities` |
| `joystickRumble`, `joystickRumbleTriggers` | `gamepadRumble`, `gamepadRumbleTriggers` |
| `setJoystickLED`, `setJoystickPlayerIndex` | `setGamepadLED`, `setGamepadPlayerIndex` |

The opened device names, paths, serials and mapping strings are copied.
Unavailable strings produce structured failures. USB identity fields
use SDL's zero-for-unavailable convention. Power state and device type
retain native codes. Optional power percentages and player indices use
`Maybe` values. Controller capabilities are copied from read-only SDL
properties without retaining or modifying their property group.

The native joystick axis, button and hat reads distinguish an invalid
index from valid zero or false values. The index is checked against
the live device under the SDL joystick lock. `readJoystickAxis`,
`readJoystickButton`, `readJoystickHat` and `readJoystickBall` also
accept a `Fin n`. This proof bounds the caller's index, not the
dynamic device layout, so native bounds still apply. A trackball read
consumes its accumulated relative movement.

Gamepad selectors use portable physical button positions such as
`South` and `DPadUp`, not vendor-specific printed labels. Axes use
`LeftX`, `LeftY`, `RightX`, `RightY` and trigger selectors.
Unsupported mapped controls return errors. Mapped trigger values are
nonnegative, while raw joystick trigger values span signed 16-bit range.
`matchesGamepadAxis` and `matchesGamepadButton` correlate
[event data](Events.md) with these selectors. Mapping configuration is global or
instance-specific, not scoped to an open gamepad.

Joystick/gamepad event generation can be queried and controlled; both
subsystems provide explicit cache-update operations. If applications
need input while unfocused, configure SDL's background-events hint.

## Virtual devices

`withVirtualJoystick` attaches and opens a device, then closes its
joystick handle and detaches it on either returned success or error.

- `RawControls axes buttons hats balls` describes arbitrary control counts.
- `StandardGamepad` exposes all standard mapped axes and buttons.
- `StandardGamepadWithTouchSensors` additionally exposes one two-finger
  touchpad, a three-axis accelerometer and a three-axis gyroscope.

The standardized configurations initialize the gamepad subsystem.
The virtual device uses SDL's virtual driver, not a synthetic physical
input event. Updates become visible after `updateJoysticks`,
`updateGamepads`, or normal SDL event pumping. The extended layout
uses only a static native sensor-enable callback, not a retained Idris
closure. Virtual sensor samples contain exactly three values and carry
a nanosecond timestamp.

Use `getJoystickLayout` to inspect the opened device's actual control
counts. SDL's virtual driver may report zero trackballs even when one
was requested in `RawControls`. In that case, `setVirtualBall` returns
a structured error rather than reporting success for motion that cannot
be read. Tests explicitly report when positive trackball motion checks
are skipped, and still verify rejection of unavailable trackball indices.
Axis, button and hat counts and state checks remain mandatory.

```idris
demo : IO (Either SDLError Int16)
demo = withVirtualJoystick
  (MkVirtualJoystickConfig "demo" 0 0 StandardGamepad) $ \v =>
    withGamepad (virtualJoystickID v) $ \pad =>
      case !(setVirtualGamepadAxis v LeftX 16384) of
        Left err => pure (Left err)
        Right () => case !updateGamepads of
          Left err => pure (Left err)
          Right () => getGamepadAxis pad LeftX
```

Use `prepareMain` before the demo. The ordinary SDL build must enable
virtual joystick support. The native and Idris2 test suites require it.

## Touch and pen

`getTouchDevices`, `getTouchDeviceName`, `getTouchDeviceType` and
`getTouchFingers` return identifiers, native type codes and independent
finger snapshots. Some platforms only enumerate a touch device after
its first contact. Finger coordinates are normalized; interpret them
according to the device type.

Pen input uses proximity, touch, motion, button and axis
[events](Events.md). `getPenDeviceType` queries the SDL 3.4 device type for an
observed pen ID. `matchesPenAxis` identifies pressure, tilt, distance,
rotation, slider and tangential pressure. Synthetic pointer detection
helpers distinguish `isTouchMouse`, `isMouseTouch`, `isPenMouse`,
and `isPenTouch`. SDL has no general pen enumeration/open API.

## Sensors

Use `withSDL [Sensor]` to enumerate standalone sensors and `withSensor`
to open one. Sensor type codes and platform-specific type values are
preserved. `getSensorSample n` returns a `Vect n Double`, validating
the requested count from 1 to 16 and the native call's success. The
application must know the appropriate sample length for its sensor.
Accelerometer and gyroscope samples normally contain three entries,
in m/s² and rad/s respectively.

Gamepad sensors have their own capability, enable, rate and sample APIs.
Enable a supported sensor before sampling. `getGamepadSensorSample`
also returns a length-indexed vector. `matchesSensorKind` matches
native sensor codes against the portable sensor selection.

## Haptic feedback

Enumerate with `withSDL [Haptic]` and `getHaptics`. Open a device
directly with `withHaptic`, or use `withHapticFromJoystick` inside a
joystick scope. Check `getHapticFeatures` and `hasHapticFeature`
before using optional hardware features.

Simple rumble requires `hapticInitRumble` and supports a strength
between zero and one with a millisecond duration. Effects currently
support constant force, sinusoidal force and left/right motor feedback.
A scoped effect created with `withHapticEffect` retains the exact
native parent device and effect ID, and supports run, update, stop
and status. It is destroyed before its parent can close. The native
driver can reject unsupported effects or property values.

Device gain and autocenter are bounded to 0 through 100. Effect directions
are in hundredths of a degree and durations in milliseconds. The
native status query may report false on hardware lacking status support.

## Resource and implementation limits

The binding closes and invalidates owned aliases on normal returned
success or failure. It does not offer exception-safe cleanup for
arbitrary runtime exceptions. No SDL device pointers are returned by
safe operations, and no asynchronous Idris callback is retained.
There is no guarantee that a device cannot disconnect between
successive queries. Do not close a borrowed pointer through raw FFI.

The scope covers major device operations, not every SDL API. Remaining
work includes arbitrary haptic effect unions (custom waveforms,
conditions and ramps), controller binding introspection, custom reports,
general virtual device callbacks and custom virtual sensor layouts.
Physical hardware, platform-specific behavior, effect playback and
native runtime execution have not been validated in the implementation
environment.

## References

- https://wiki.libsdl.org/SDL3/CategoryJoystick
- https://wiki.libsdl.org/SDL3/CategoryGamepad
- https://wiki.libsdl.org/SDL3/CategoryTouch
- https://wiki.libsdl.org/SDL3/CategoryPen
- https://wiki.libsdl.org/SDL3/CategoryHaptic
- https://wiki.libsdl.org/SDL3/CategorySensor
- https://wiki.libsdl.org/SDL3/SDL_VirtualJoystickDesc
- https://wiki.libsdl.org/SDL3/SDL_SetJoystickVirtualAxis
