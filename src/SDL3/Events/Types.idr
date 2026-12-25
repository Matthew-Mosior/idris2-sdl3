module SDL3.Events.Types

import public SDL3.Events.Kinds
import public SDL3.Render.Types

%default total

||| The exact native event type, including unknown future and application events.
|||
public export
record EventTypeCode where
  constructor MkEventTypeCode
  value : Bits32

public export
Eq EventTypeCode where
  MkEventTypeCode x == MkEventTypeCode y = x == y

public export
Show EventTypeCode where
  show (MkEventTypeCode value) = show value

||| Inclusive selection for inspecting or manipulating the existing event queue.
|||
public export
data EventSelection = AllEvents | OnlyEvent EventTypeCode | BetweenEvents EventTypeCode EventTypeCode

||| Physical keyboard scancode, independent of keyboard layout.
|||
public export
record Scancode where
  constructor MkScancode
  value : Bits32

public export
Eq Scancode where
  MkScancode x == MkScancode y = x == y

||| Logical keycode, dependent on keyboard layout and SDL key options.
|||
public export
record Keycode where
  constructor MkKeycode
  value : Bits32

public export
Eq Keycode where
  MkKeycode x == MkKeycode y = x == y

||| Native modifier bits, preserving unrecognized bits.
|||
public export
record KeyModifiers where
  constructor MkKeyModifiers
  bits : Bits32

||| Individual and combined modifier queries.
|||
public export
data KeyModifier = LeftShift | RightShift | LeftControl | RightControl
                 | LeftAlt | RightAlt | LeftGUI | RightGUI | NumLock | CapsLock
                 | ModeModifier | ScrollLock | AnyShift | AnyControl | AnyAlt | AnyGUI

||| A native KeyboardID instance identifier, not an owned device handle.
|||
public export
record KeyboardID where
  constructor MkKeyboardID
  value : Bits32

public export
Eq KeyboardID where
  MkKeyboardID x == MkKeyboardID y = x == y

||| A native MouseID instance identifier, not an owned device handle.
|||
public export
record MouseID where
  constructor MkMouseID
  value : Bits32

public export
Eq MouseID where
  MkMouseID x == MkMouseID y = x == y

||| A native JoystickID instance identifier, not an owned device handle.
|||
public export
record JoystickID where
  constructor MkJoystickID
  value : Bits32

public export
Eq JoystickID where
  MkJoystickID x == MkJoystickID y = x == y

||| A native TouchID instance identifier, not an owned device handle.
|||
public export
record TouchID where
  constructor MkTouchID
  value : Bits64

public export
Eq TouchID where
  MkTouchID x == MkTouchID y = x == y

||| A native FingerID instance identifier, not an owned device handle.
|||
public export
record FingerID where
  constructor MkFingerID
  value : Bits64

public export
Eq FingerID where
  MkFingerID x == MkFingerID y = x == y

||| A native PenID instance identifier, not an owned device handle.
|||
public export
record PenID where
  constructor MkPenID
  value : Bits32

public export
Eq PenID where
  MkPenID x == MkPenID y = x == y

||| A native AudioDeviceID instance identifier, not an owned device handle.
|||
public export
record AudioDeviceID where
  constructor MkAudioDeviceID
  value : Bits32

public export
Eq AudioDeviceID where
  MkAudioDeviceID x == MkAudioDeviceID y = x == y

||| A native CameraDeviceID instance identifier, not an owned device handle.
|||
public export
record CameraDeviceID where
  constructor MkCameraDeviceID
  value : Bits32

public export
Eq CameraDeviceID where
  MkCameraDeviceID x == MkCameraDeviceID y = x == y

||| A native SensorID instance identifier, not an owned device handle.
|||
public export
record SensorID where
  constructor MkSensorID
  value : Bits32

public export
Eq SensorID where
  MkSensorID x == MkSensorID y = x == y

||| Copied keyboard data, including both the physical and logical key.
|||
public export
record KeyboardEvent where
  constructor MkKeyboardEvent
  window : Maybe WindowID
  device : KeyboardID
  scancode : Scancode
  keycode : Keycode
  modifiers : KeyModifiers
  rawScancode : Bits16
  pressed : Bool
  repeated : Bool

||| Copied mouse motion information in window coordinates.
|||
public export
record MouseMotionEvent where
  constructor MkMouseMotionEvent
  window : Maybe WindowID
  device : MouseID
  buttons : Bits32
  position : FPoint
  delta : FPoint

||| Copied mouse button information.
|||
public export
record MouseButtonEvent where
  constructor MkMouseButtonEvent
  window : Maybe WindowID
  device : MouseID
  button : Bits8
  pressed : Bool
  clicks : Bits8
  position : FPoint

||| Native mouse wheel direction code, precise scroll, mouse position, and whole ticks.
|||
public export
record MouseWheelEvent where
  constructor MkMouseWheelEvent
  window : Maybe WindowID
  device : MouseID
  direction : Bits32
  scroll : FPoint
  mousePosition : FPoint
  ticks : Point

||| A pointer-free user event. Foreign pointer presence is reported but never dereferenced.
|||
public export
record UserEvent where
  constructor MkUserEvent
  window : Maybe WindowID
  code : Int32
  hasData1 : Bool
  hasData2 : Bool

||| A text editing composition or candidate selection is represented by signed native offsets.
||| Negative one remains the native sentinel for an unavailable offset or selection.
|||
public export
data EventPayload
  = NoEventData
  | UserData UserEvent
  | DisplayData DisplayID Int32 Int32
  | WindowData WindowID Int32 Int32
  | KeyData KeyboardEvent
  | TextInputData (Maybe WindowID) (Maybe String)
  | TextEditingData (Maybe WindowID) Int32 Int32 (Maybe String)
  | TextCandidatesData (Maybe WindowID) Int32 Bool (List String)
  | MouseMotionData MouseMotionEvent
  | MouseButtonData MouseButtonEvent
  | MouseWheelData MouseWheelEvent
  | KeyboardDeviceData KeyboardID
  | MouseDeviceData MouseID
  | JoystickDeviceData JoystickID
  | JoystickAxisData JoystickID Bits8 Int16
  | JoystickBallData JoystickID Bits8 Int16 Int16
  | JoystickHatData JoystickID Bits8 Bits8
  | JoystickButtonData JoystickID Bits8 Bool
  | JoystickBatteryData JoystickID Int32 Int32
  | GamepadDeviceData JoystickID
  | GamepadAxisData JoystickID Bits8 Int16
  | GamepadButtonData JoystickID Bits8 Bool
  | GamepadTouchpadData JoystickID Int32 Int32 FPoint Double
  | GamepadSensorData JoystickID Int32 Bits64 (List Double)
  | FingerData (Maybe WindowID) TouchID FingerID FPoint FPoint Double
  | ClipboardData Bool (List String)
  | DropData (Maybe WindowID) (Maybe FPoint) (Maybe String) (Maybe String)
  | AudioDeviceData AudioDeviceID Bool
  | SensorData SensorID Bits64 (List Double)
  | CameraDeviceData CameraDeviceID
  | RenderData WindowID
  | PenProximityData (Maybe WindowID) PenID
  | PenTouchData (Maybe WindowID) PenID Bits32 Bool Bool FPoint
  | PenButtonData (Maybe WindowID) PenID Bits32 Bits8 Bool FPoint
  | PenMotionData (Maybe WindowID) PenID Bits32 FPoint
  | PenAxisData (Maybe WindowID) PenID Bits32 Bits32 FPoint Double
  | PinchData (Maybe WindowID) Double
  | UnknownData

||| An independently copied event value. Timestamp uses SDL's nanosecond tick clock.
|||
public export
record Event where
  constructor MkEvent
  eventType : EventTypeCode
  timestamp : Bits64
  kind : EventKind
  payload : EventPayload

||| A successfully queued event or a request discarded by an existing native event filter.
|||
public export
data PushResult = Queued | Filtered

||| Dispatch loop state. Stop returns the final result.
|||
public export
data LoopStep state result = Continue state | Stop result

||| A copied current mouse state or a consumed relative movement sample.
|||
public export
record MouseState where
  constructor MkMouseState
  position : FPoint
  buttons : Bits32
