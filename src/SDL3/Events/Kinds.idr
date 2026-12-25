module SDL3.Events.Kinds

%default total

||| Native event classification. Unrecognized event codes remain available in Event.
|||
public export
data EventKind
  = UnknownKind
  | UserKind
  | QuitRequested
  | Terminating
  | LowMemory
  | WillEnterBackground
  | DidEnterBackground
  | WillEnterForeground
  | DidEnterForeground
  | LocaleChanged
  | SystemThemeChanged
  | KeymapChanged
  | DisplayOrientation
  | DisplayAdded
  | DisplayRemoved
  | DisplayMoved
  | DisplayDesktopModeChanged
  | DisplayCurrentModeChanged
  | DisplayContentScaleChanged
  | DisplayUsableBoundsChanged
  | WindowShown
  | WindowHidden
  | WindowExposed
  | WindowMoved
  | WindowResized
  | WindowPixelSizeChanged
  | WindowMetalViewResized
  | WindowMinimized
  | WindowMaximized
  | WindowRestored
  | WindowMouseEnter
  | WindowMouseLeave
  | WindowFocusGained
  | WindowFocusLost
  | WindowCloseRequested
  | WindowHitTest
  | WindowIccprofChanged
  | WindowDisplayChanged
  | WindowDisplayScaleChanged
  | WindowSafeAreaChanged
  | WindowOccluded
  | WindowEnterFullscreen
  | WindowLeaveFullscreen
  | WindowDestroyed
  | WindowHdrStateChanged
  | KeyDown
  | KeyUp
  | TextInput
  | TextEditing
  | TextEditingCandidates
  | MouseMotion
  | MouseButtonDown
  | MouseButtonUp
  | MouseWheel
  | KeyboardAdded
  | KeyboardRemoved
  | MouseAdded
  | MouseRemoved
  | JoystickAdded
  | JoystickRemoved
  | JoystickUpdateComplete
  | JoystickAxisMotion
  | JoystickBallMotion
  | JoystickHatMotion
  | JoystickButtonDown
  | JoystickButtonUp
  | JoystickBatteryUpdated
  | GamepadAdded
  | GamepadRemoved
  | GamepadRemapped
  | GamepadUpdateComplete
  | GamepadSteamHandleUpdated
  | GamepadAxisMotion
  | GamepadButtonDown
  | GamepadButtonUp
  | GamepadTouchpadDown
  | GamepadTouchpadMotion
  | GamepadTouchpadUp
  | GamepadSensorUpdate
  | FingerDown
  | FingerUp
  | FingerMotion
  | FingerCanceled
  | ClipboardUpdate
  | DropFile
  | DropText
  | DropBegin
  | DropComplete
  | DropPosition
  | AudioDeviceAdded
  | AudioDeviceRemoved
  | AudioDeviceFormatChanged
  | SensorUpdate
  | CameraDeviceAdded
  | CameraDeviceRemoved
  | CameraDeviceApproved
  | CameraDeviceDenied
  | RenderTargetsReset
  | RenderDeviceReset
  | RenderDeviceLost
  | PenProximityIn
  | PenProximityOut
  | PenDown
  | PenUp
  | PenButtonDown
  | PenButtonUp
  | PenMotion
  | PenAxis
  | PinchBegin
  | PinchUpdate
  | PinchEnd
  | ScreenKeyboardShown
  | ScreenKeyboardHidden

||| Maps an event kind to its stable shim tag.
|||
public export
eventKindTag : EventKind -> Bits32
eventKindTag UnknownKind = 0
eventKindTag UserKind = 1
eventKindTag QuitRequested = 2
eventKindTag Terminating = 3
eventKindTag LowMemory = 4
eventKindTag WillEnterBackground = 5
eventKindTag DidEnterBackground = 6
eventKindTag WillEnterForeground = 7
eventKindTag DidEnterForeground = 8
eventKindTag LocaleChanged = 9
eventKindTag SystemThemeChanged = 10
eventKindTag KeymapChanged = 11
eventKindTag DisplayOrientation = 12
eventKindTag DisplayAdded = 13
eventKindTag DisplayRemoved = 14
eventKindTag DisplayMoved = 15
eventKindTag DisplayDesktopModeChanged = 16
eventKindTag DisplayCurrentModeChanged = 17
eventKindTag DisplayContentScaleChanged = 18
eventKindTag DisplayUsableBoundsChanged = 19
eventKindTag WindowShown = 20
eventKindTag WindowHidden = 21
eventKindTag WindowExposed = 22
eventKindTag WindowMoved = 23
eventKindTag WindowResized = 24
eventKindTag WindowPixelSizeChanged = 25
eventKindTag WindowMetalViewResized = 26
eventKindTag WindowMinimized = 27
eventKindTag WindowMaximized = 28
eventKindTag WindowRestored = 29
eventKindTag WindowMouseEnter = 30
eventKindTag WindowMouseLeave = 31
eventKindTag WindowFocusGained = 32
eventKindTag WindowFocusLost = 33
eventKindTag WindowCloseRequested = 34
eventKindTag WindowHitTest = 35
eventKindTag WindowIccprofChanged = 36
eventKindTag WindowDisplayChanged = 37
eventKindTag WindowDisplayScaleChanged = 38
eventKindTag WindowSafeAreaChanged = 39
eventKindTag WindowOccluded = 40
eventKindTag WindowEnterFullscreen = 41
eventKindTag WindowLeaveFullscreen = 42
eventKindTag WindowDestroyed = 43
eventKindTag WindowHdrStateChanged = 44
eventKindTag KeyDown = 45
eventKindTag KeyUp = 46
eventKindTag TextInput = 47
eventKindTag TextEditing = 48
eventKindTag TextEditingCandidates = 49
eventKindTag MouseMotion = 50
eventKindTag MouseButtonDown = 51
eventKindTag MouseButtonUp = 52
eventKindTag MouseWheel = 53
eventKindTag KeyboardAdded = 54
eventKindTag KeyboardRemoved = 55
eventKindTag MouseAdded = 56
eventKindTag MouseRemoved = 57
eventKindTag JoystickAdded = 58
eventKindTag JoystickRemoved = 59
eventKindTag JoystickUpdateComplete = 60
eventKindTag JoystickAxisMotion = 61
eventKindTag JoystickBallMotion = 62
eventKindTag JoystickHatMotion = 63
eventKindTag JoystickButtonDown = 64
eventKindTag JoystickButtonUp = 65
eventKindTag JoystickBatteryUpdated = 66
eventKindTag GamepadAdded = 67
eventKindTag GamepadRemoved = 68
eventKindTag GamepadRemapped = 69
eventKindTag GamepadUpdateComplete = 70
eventKindTag GamepadSteamHandleUpdated = 71
eventKindTag GamepadAxisMotion = 72
eventKindTag GamepadButtonDown = 73
eventKindTag GamepadButtonUp = 74
eventKindTag GamepadTouchpadDown = 75
eventKindTag GamepadTouchpadMotion = 76
eventKindTag GamepadTouchpadUp = 77
eventKindTag GamepadSensorUpdate = 78
eventKindTag FingerDown = 79
eventKindTag FingerUp = 80
eventKindTag FingerMotion = 81
eventKindTag FingerCanceled = 82
eventKindTag ClipboardUpdate = 83
eventKindTag DropFile = 84
eventKindTag DropText = 85
eventKindTag DropBegin = 86
eventKindTag DropComplete = 87
eventKindTag DropPosition = 88
eventKindTag AudioDeviceAdded = 89
eventKindTag AudioDeviceRemoved = 90
eventKindTag AudioDeviceFormatChanged = 91
eventKindTag SensorUpdate = 92
eventKindTag CameraDeviceAdded = 93
eventKindTag CameraDeviceRemoved = 94
eventKindTag CameraDeviceApproved = 95
eventKindTag CameraDeviceDenied = 96
eventKindTag RenderTargetsReset = 97
eventKindTag RenderDeviceReset = 98
eventKindTag RenderDeviceLost = 99
eventKindTag PenProximityIn = 100
eventKindTag PenProximityOut = 101
eventKindTag PenDown = 102
eventKindTag PenUp = 103
eventKindTag PenButtonDown = 104
eventKindTag PenButtonUp = 105
eventKindTag PenMotion = 106
eventKindTag PenAxis = 107
eventKindTag PinchBegin = 108
eventKindTag PinchUpdate = 109
eventKindTag PinchEnd = 110
eventKindTag ScreenKeyboardShown = 111
eventKindTag ScreenKeyboardHidden = 112

||| Decodes a stable shim tag, preserving unknown kinds.
|||
public export
decodeEventKind : Bits32 -> EventKind
decodeEventKind 1 = UserKind
decodeEventKind 2 = QuitRequested
decodeEventKind 3 = Terminating
decodeEventKind 4 = LowMemory
decodeEventKind 5 = WillEnterBackground
decodeEventKind 6 = DidEnterBackground
decodeEventKind 7 = WillEnterForeground
decodeEventKind 8 = DidEnterForeground
decodeEventKind 9 = LocaleChanged
decodeEventKind 10 = SystemThemeChanged
decodeEventKind 11 = KeymapChanged
decodeEventKind 12 = DisplayOrientation
decodeEventKind 13 = DisplayAdded
decodeEventKind 14 = DisplayRemoved
decodeEventKind 15 = DisplayMoved
decodeEventKind 16 = DisplayDesktopModeChanged
decodeEventKind 17 = DisplayCurrentModeChanged
decodeEventKind 18 = DisplayContentScaleChanged
decodeEventKind 19 = DisplayUsableBoundsChanged
decodeEventKind 20 = WindowShown
decodeEventKind 21 = WindowHidden
decodeEventKind 22 = WindowExposed
decodeEventKind 23 = WindowMoved
decodeEventKind 24 = WindowResized
decodeEventKind 25 = WindowPixelSizeChanged
decodeEventKind 26 = WindowMetalViewResized
decodeEventKind 27 = WindowMinimized
decodeEventKind 28 = WindowMaximized
decodeEventKind 29 = WindowRestored
decodeEventKind 30 = WindowMouseEnter
decodeEventKind 31 = WindowMouseLeave
decodeEventKind 32 = WindowFocusGained
decodeEventKind 33 = WindowFocusLost
decodeEventKind 34 = WindowCloseRequested
decodeEventKind 35 = WindowHitTest
decodeEventKind 36 = WindowIccprofChanged
decodeEventKind 37 = WindowDisplayChanged
decodeEventKind 38 = WindowDisplayScaleChanged
decodeEventKind 39 = WindowSafeAreaChanged
decodeEventKind 40 = WindowOccluded
decodeEventKind 41 = WindowEnterFullscreen
decodeEventKind 42 = WindowLeaveFullscreen
decodeEventKind 43 = WindowDestroyed
decodeEventKind 44 = WindowHdrStateChanged
decodeEventKind 45 = KeyDown
decodeEventKind 46 = KeyUp
decodeEventKind 47 = TextInput
decodeEventKind 48 = TextEditing
decodeEventKind 49 = TextEditingCandidates
decodeEventKind 50 = MouseMotion
decodeEventKind 51 = MouseButtonDown
decodeEventKind 52 = MouseButtonUp
decodeEventKind 53 = MouseWheel
decodeEventKind 54 = KeyboardAdded
decodeEventKind 55 = KeyboardRemoved
decodeEventKind 56 = MouseAdded
decodeEventKind 57 = MouseRemoved
decodeEventKind 58 = JoystickAdded
decodeEventKind 59 = JoystickRemoved
decodeEventKind 60 = JoystickUpdateComplete
decodeEventKind 61 = JoystickAxisMotion
decodeEventKind 62 = JoystickBallMotion
decodeEventKind 63 = JoystickHatMotion
decodeEventKind 64 = JoystickButtonDown
decodeEventKind 65 = JoystickButtonUp
decodeEventKind 66 = JoystickBatteryUpdated
decodeEventKind 67 = GamepadAdded
decodeEventKind 68 = GamepadRemoved
decodeEventKind 69 = GamepadRemapped
decodeEventKind 70 = GamepadUpdateComplete
decodeEventKind 71 = GamepadSteamHandleUpdated
decodeEventKind 72 = GamepadAxisMotion
decodeEventKind 73 = GamepadButtonDown
decodeEventKind 74 = GamepadButtonUp
decodeEventKind 75 = GamepadTouchpadDown
decodeEventKind 76 = GamepadTouchpadMotion
decodeEventKind 77 = GamepadTouchpadUp
decodeEventKind 78 = GamepadSensorUpdate
decodeEventKind 79 = FingerDown
decodeEventKind 80 = FingerUp
decodeEventKind 81 = FingerMotion
decodeEventKind 82 = FingerCanceled
decodeEventKind 83 = ClipboardUpdate
decodeEventKind 84 = DropFile
decodeEventKind 85 = DropText
decodeEventKind 86 = DropBegin
decodeEventKind 87 = DropComplete
decodeEventKind 88 = DropPosition
decodeEventKind 89 = AudioDeviceAdded
decodeEventKind 90 = AudioDeviceRemoved
decodeEventKind 91 = AudioDeviceFormatChanged
decodeEventKind 92 = SensorUpdate
decodeEventKind 93 = CameraDeviceAdded
decodeEventKind 94 = CameraDeviceRemoved
decodeEventKind 95 = CameraDeviceApproved
decodeEventKind 96 = CameraDeviceDenied
decodeEventKind 97 = RenderTargetsReset
decodeEventKind 98 = RenderDeviceReset
decodeEventKind 99 = RenderDeviceLost
decodeEventKind 100 = PenProximityIn
decodeEventKind 101 = PenProximityOut
decodeEventKind 102 = PenDown
decodeEventKind 103 = PenUp
decodeEventKind 104 = PenButtonDown
decodeEventKind 105 = PenButtonUp
decodeEventKind 106 = PenMotion
decodeEventKind 107 = PenAxis
decodeEventKind 108 = PinchBegin
decodeEventKind 109 = PinchUpdate
decodeEventKind 110 = PinchEnd
decodeEventKind 111 = ScreenKeyboardShown
decodeEventKind 112 = ScreenKeyboardHidden
decodeEventKind _ = UnknownKind

public export
Eq EventKind where
  x == y = eventKindTag x == eventKindTag y

public export
Show EventKind where
  show UnknownKind = "UnknownKind"
  show UserKind = "UserKind"
  show QuitRequested = "QuitRequested"
  show Terminating = "Terminating"
  show LowMemory = "LowMemory"
  show WillEnterBackground = "WillEnterBackground"
  show DidEnterBackground = "DidEnterBackground"
  show WillEnterForeground = "WillEnterForeground"
  show DidEnterForeground = "DidEnterForeground"
  show LocaleChanged = "LocaleChanged"
  show SystemThemeChanged = "SystemThemeChanged"
  show KeymapChanged = "KeymapChanged"
  show DisplayOrientation = "DisplayOrientation"
  show DisplayAdded = "DisplayAdded"
  show DisplayRemoved = "DisplayRemoved"
  show DisplayMoved = "DisplayMoved"
  show DisplayDesktopModeChanged = "DisplayDesktopModeChanged"
  show DisplayCurrentModeChanged = "DisplayCurrentModeChanged"
  show DisplayContentScaleChanged = "DisplayContentScaleChanged"
  show DisplayUsableBoundsChanged = "DisplayUsableBoundsChanged"
  show WindowShown = "WindowShown"
  show WindowHidden = "WindowHidden"
  show WindowExposed = "WindowExposed"
  show WindowMoved = "WindowMoved"
  show WindowResized = "WindowResized"
  show WindowPixelSizeChanged = "WindowPixelSizeChanged"
  show WindowMetalViewResized = "WindowMetalViewResized"
  show WindowMinimized = "WindowMinimized"
  show WindowMaximized = "WindowMaximized"
  show WindowRestored = "WindowRestored"
  show WindowMouseEnter = "WindowMouseEnter"
  show WindowMouseLeave = "WindowMouseLeave"
  show WindowFocusGained = "WindowFocusGained"
  show WindowFocusLost = "WindowFocusLost"
  show WindowCloseRequested = "WindowCloseRequested"
  show WindowHitTest = "WindowHitTest"
  show WindowIccprofChanged = "WindowIccprofChanged"
  show WindowDisplayChanged = "WindowDisplayChanged"
  show WindowDisplayScaleChanged = "WindowDisplayScaleChanged"
  show WindowSafeAreaChanged = "WindowSafeAreaChanged"
  show WindowOccluded = "WindowOccluded"
  show WindowEnterFullscreen = "WindowEnterFullscreen"
  show WindowLeaveFullscreen = "WindowLeaveFullscreen"
  show WindowDestroyed = "WindowDestroyed"
  show WindowHdrStateChanged = "WindowHdrStateChanged"
  show KeyDown = "KeyDown"
  show KeyUp = "KeyUp"
  show TextInput = "TextInput"
  show TextEditing = "TextEditing"
  show TextEditingCandidates = "TextEditingCandidates"
  show MouseMotion = "MouseMotion"
  show MouseButtonDown = "MouseButtonDown"
  show MouseButtonUp = "MouseButtonUp"
  show MouseWheel = "MouseWheel"
  show KeyboardAdded = "KeyboardAdded"
  show KeyboardRemoved = "KeyboardRemoved"
  show MouseAdded = "MouseAdded"
  show MouseRemoved = "MouseRemoved"
  show JoystickAdded = "JoystickAdded"
  show JoystickRemoved = "JoystickRemoved"
  show JoystickUpdateComplete = "JoystickUpdateComplete"
  show JoystickAxisMotion = "JoystickAxisMotion"
  show JoystickBallMotion = "JoystickBallMotion"
  show JoystickHatMotion = "JoystickHatMotion"
  show JoystickButtonDown = "JoystickButtonDown"
  show JoystickButtonUp = "JoystickButtonUp"
  show JoystickBatteryUpdated = "JoystickBatteryUpdated"
  show GamepadAdded = "GamepadAdded"
  show GamepadRemoved = "GamepadRemoved"
  show GamepadRemapped = "GamepadRemapped"
  show GamepadUpdateComplete = "GamepadUpdateComplete"
  show GamepadSteamHandleUpdated = "GamepadSteamHandleUpdated"
  show GamepadAxisMotion = "GamepadAxisMotion"
  show GamepadButtonDown = "GamepadButtonDown"
  show GamepadButtonUp = "GamepadButtonUp"
  show GamepadTouchpadDown = "GamepadTouchpadDown"
  show GamepadTouchpadMotion = "GamepadTouchpadMotion"
  show GamepadTouchpadUp = "GamepadTouchpadUp"
  show GamepadSensorUpdate = "GamepadSensorUpdate"
  show FingerDown = "FingerDown"
  show FingerUp = "FingerUp"
  show FingerMotion = "FingerMotion"
  show FingerCanceled = "FingerCanceled"
  show ClipboardUpdate = "ClipboardUpdate"
  show DropFile = "DropFile"
  show DropText = "DropText"
  show DropBegin = "DropBegin"
  show DropComplete = "DropComplete"
  show DropPosition = "DropPosition"
  show AudioDeviceAdded = "AudioDeviceAdded"
  show AudioDeviceRemoved = "AudioDeviceRemoved"
  show AudioDeviceFormatChanged = "AudioDeviceFormatChanged"
  show SensorUpdate = "SensorUpdate"
  show CameraDeviceAdded = "CameraDeviceAdded"
  show CameraDeviceRemoved = "CameraDeviceRemoved"
  show CameraDeviceApproved = "CameraDeviceApproved"
  show CameraDeviceDenied = "CameraDeviceDenied"
  show RenderTargetsReset = "RenderTargetsReset"
  show RenderDeviceReset = "RenderDeviceReset"
  show RenderDeviceLost = "RenderDeviceLost"
  show PenProximityIn = "PenProximityIn"
  show PenProximityOut = "PenProximityOut"
  show PenDown = "PenDown"
  show PenUp = "PenUp"
  show PenButtonDown = "PenButtonDown"
  show PenButtonUp = "PenButtonUp"
  show PenMotion = "PenMotion"
  show PenAxis = "PenAxis"
  show PinchBegin = "PinchBegin"
  show PinchUpdate = "PinchUpdate"
  show PinchEnd = "PinchEnd"
  show ScreenKeyboardShown = "ScreenKeyboardShown"
  show ScreenKeyboardHidden = "ScreenKeyboardHidden"
