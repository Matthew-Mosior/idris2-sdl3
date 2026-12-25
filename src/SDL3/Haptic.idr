module SDL3.Haptic

import Data.Bits
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Joystick
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Internal.Video
import public SDL3.Device.Types

%default total

||| An opened haptic device, closed at the end of its scope.
|||
export
data HapticHandle : Type where
  MkHapticHandle : Resource AnyPtr -> HapticHandle

||| A native effect slot paired with the exact parent device pointer.
|||
export
data HapticEffect : Type where
  MkHapticEffect : Resource (AnyPtr, Int64) -> HapticEffect

||| Effect length in milliseconds, polar direction in hundredths of a degree,
||| signed level or magnitude, and optional attack/fade lengths in milliseconds.
||| LeftRightEffect uses unsigned motor amplitudes instead of direction.
|||
public export
data HapticEffectSpec
  = ConstantEffect Bits32 Int32 Int16 Bits16 Bits16
  | SineEffect Bits32 Int32 Int16 Bits16 Bits16 Bits16
  | LeftRightEffect Bits32 Bits16 Bits16

||| An internal normalized effect descriptor, never a native union.
|||
private
record EffectFields where
  constructor MkEffectFields
  kind : Bits32
  duration : Bits32
  direction : Int64
  magnitude : Int64
  period : Bits32
  attack : Bits32
  fade : Bits32
  large : Bits32
  small : Bits32

||| Normalizes effect fields without truncating values.
|||
private
effectFields : HapticEffectSpec -> EffectFields
effectFields (ConstantEffect ms dir mag attack fade) =
  MkEffectFields 0 ms (cast dir) (cast mag) 0 (cast attack) (cast fade) 0 0
effectFields (SineEffect ms dir mag period attack fade) =
  MkEffectFields 1 ms (cast dir) (cast mag) (cast period) (cast attack) (cast fade) 0 0
effectFields (LeftRightEffect ms large small) =
  MkEffectFields 2 ms 0 0 0 0 0 (cast large) (cast small)

||| Lists haptic device IDs.
|||
export
getHaptics : IO (Either SDLError (List HapticID))
getHaptics = withDeviceCheck SDL3.Init.Haptic "SDL_GetHaptics" $
  deviceList "SDL_GetHaptics" prim__hapticDeviceList prim__hapticDeviceCount prim__hapticDeviceAt (MkHapticID . cast)

||| Copies the haptic device name before opening.
|||
export
getHapticNameForID : HapticID -> IO (Either SDLError String)
getHapticNameForID (MkHapticID id) = withDeviceCheck SDL3.Init.Haptic "SDL_GetHapticNameForID" $
  checkedString "SDL_GetHapticNameForID" (prim__hapticNameForID id)

||| Opens and closes a haptic device with its own subsystem reference.
|||
export
withHaptic : HapticID -> (HapticHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withHaptic (MkHapticID id) action = withSDL [SDL3.Init.Haptic] $
  withResource (openNative "SDL_OpenHaptic" (prim__openHaptic id))
    (primIO . prim__closeHaptic) (action . MkHapticHandle)

||| Opens haptic feedback within an existing live joystick scope.
|||
export
withHapticFromJoystick : JoystickHandle -> (HapticHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withHapticFromJoystick joystick action = unsafeWithJoystickPtr "SDL_OpenHapticFromJoystick" joystick $ \p =>
  withSDL [SDL3.Init.Haptic] $
    withResource (openNative "SDL_OpenHapticFromJoystick" (prim__openHapticFromJoystick p))
      (primIO . prim__closeHaptic) (action . MkHapticHandle)

||| Checks whether an open joystick supports haptic feedback.
|||
export
isJoystickHaptic : JoystickHandle -> IO (Either SDLError Bool)
isJoystickHaptic joystick = unsafeWithJoystickPtr "SDL_IsJoystickHaptic" joystick $ \p =>
  withDeviceCheck SDL3.Init.Haptic "SDL_IsJoystickHaptic" $ boolQuery (prim__isJoystickHaptic p)

||| Uses a live haptic handle synchronously.
|||
private
withHapticPtr : String -> HapticHandle -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
withHapticPtr op (MkHapticHandle resource) = useResource op resource

||| Reads an opened haptic device identifier.
|||
export
getHapticID : HapticHandle -> IO (Either SDLError HapticID)
getHapticID haptic = withHapticPtr "SDL_GetHapticID" haptic $ \p =>
  checkedId "SDL_GetHapticID" MkHapticID (prim__hapticID p)

||| Copies an open device's name.
|||
export
getHapticName : HapticHandle -> IO (Either SDLError String)
getHapticName haptic = withHapticPtr "SDL_GetHapticName" haptic $ \p =>
  checkedString "SDL_GetHapticName" (prim__hapticName p)

||| Queries the native haptic feature mask.
|||
export
getHapticFeatures : HapticHandle -> IO (Either SDLError Bits32)
getHapticFeatures haptic = withHapticPtr "SDL_GetHapticFeatures" haptic $ \p => do
  clearError
  mask <- primIO (prim__hapticFeatures p)
  message <- getError
  if mask == 0 && message /= "" then pure (Left (MkSDLError "SDL_GetHapticFeatures" message))
     else pure (Right mask)

||| Checks whether a copied feature mask contains a particular native feature.
|||
export
hasHapticFeature : Bits32 -> HapticFeature -> IO Bool
hasHapticFeature mask feature = do
  bit <- primIO (prim__hapticFeatureCode (hapticFeatureTag feature))
  pure ((mask .&. bit) /= 0)

||| Queries the device axes capacity.
|||
export
getHapticAxes : HapticHandle -> IO (Either SDLError Nat)
getHapticAxes haptic = withHapticPtr "haptic axes" haptic $ \p =>
  checkedCount "haptic axes" (prim__hapticAxes p)

||| Queries the device maxeffects capacity.
|||
export
getHapticMaxEffects : HapticHandle -> IO (Either SDLError Nat)
getHapticMaxEffects haptic = withHapticPtr "haptic maxeffects" haptic $ \p =>
  checkedCount "haptic maxeffects" (prim__hapticMaxEffects p)

||| Queries the device maxplaying capacity.
|||
export
getHapticMaxPlaying : HapticHandle -> IO (Either SDLError Nat)
getHapticMaxPlaying haptic = withHapticPtr "haptic maxplaying" haptic $ \p =>
  checkedCount "haptic maxplaying" (prim__hapticMaxPlaying p)

||| Invokes the native RumbleSupported operation.
|||
export
hapticRumbleSupported : HapticHandle -> IO (Either SDLError Bool)
hapticRumbleSupported haptic = withHapticPtr "haptic RumbleSupported" haptic $ \p =>
  boolQuery (prim__hapticRumbleSupported p)

||| Invokes the native InitRumble operation.
|||
export
hapticInitRumble : HapticHandle -> IO (Either SDLError ())
hapticInitRumble haptic = withHapticPtr "haptic InitRumble" haptic $ \p =>
  check "haptic InitRumble" (prim__hapticInitRumble p)

||| Invokes the native StopRumble operation.
|||
export
hapticStopRumble : HapticHandle -> IO (Either SDLError ())
hapticStopRumble haptic = withHapticPtr "haptic StopRumble" haptic $ \p =>
  check "haptic StopRumble" (prim__hapticStopRumble p)

||| Invokes the native Pause operation.
|||
export
hapticPause : HapticHandle -> IO (Either SDLError ())
hapticPause haptic = withHapticPtr "haptic Pause" haptic $ \p =>
  check "haptic Pause" (prim__hapticPause p)

||| Invokes the native Resume operation.
|||
export
hapticResume : HapticHandle -> IO (Either SDLError ())
hapticResume haptic = withHapticPtr "haptic Resume" haptic $ \p =>
  check "haptic Resume" (prim__hapticResume p)

||| Invokes the native StopEffects operation.
|||
export
hapticStopEffects : HapticHandle -> IO (Either SDLError ())
hapticStopEffects haptic = withHapticPtr "haptic StopEffects" haptic $ \p =>
  check "haptic StopEffects" (prim__hapticStopEffects p)

||| Sets a percentage between 0 and 100.
|||
export
setHapticGain : HapticHandle -> Bits8 -> IO (Either SDLError ())
setHapticGain haptic percent = withHapticPtr "SDL_SetHapticGain" haptic $ \p =>
  check "SDL_SetHapticGain" (prim__hapticSetGain p (cast percent))

||| Sets a percentage between 0 and 100.
|||
export
setHapticAutocenter : HapticHandle -> Bits8 -> IO (Either SDLError ())
setHapticAutocenter haptic percent = withHapticPtr "SDL_SetHapticAutocenter" haptic $ \p =>
  check "SDL_SetHapticAutocenter" (prim__hapticSetAutocenter p (cast percent))

||| Plays initialized rumble with strength in 0 through 1 and duration in milliseconds.
|||
export
hapticPlayRumble : HapticHandle -> Double -> Bits32 -> IO (Either SDLError ())
hapticPlayRumble haptic strength ms = withHapticPtr "SDL_PlayHapticRumble" haptic $ \p =>
  check "SDL_PlayHapticRumble" (prim__hapticPlayRumble p strength ms)

||| Checks whether the device supports a normalized effect template.
|||
export
hapticEffectSupported : HapticHandle -> HapticEffectSpec -> IO (Either SDLError Bool)
hapticEffectSupported haptic spec = withHapticPtr "SDL_HapticEffectSupported" haptic $ \p =>
  let s = effectFields spec in
    boolQuery (prim__hapticEffectSupported p s.kind s.duration s.direction s.magnitude
      s.period s.attack s.fade s.large s.small)

||| Creates an effect and destroys it before the owning haptic scope exits.
|||
export
withHapticEffect : HapticHandle -> HapticEffectSpec ->
                   (HapticEffect -> IO (Either SDLError a)) -> IO (Either SDLError a)
withHapticEffect haptic spec action = withHapticPtr "SDL_CreateHapticEffect" haptic $ \p =>
  let s = effectFields spec in
    withResource
      (map (map (p,)) (checkedInt "SDL_CreateHapticEffect" (-1)
        (prim__hapticCreateEffect p s.kind s.duration s.direction s.magnitude s.period s.attack s.fade s.large s.small)))
      (\(ptr,id) => primIO (prim__hapticDestroyEffect ptr id)) (action . MkHapticEffect)

||| Updates an owned effect. SDL may reject a change of effect type.
|||
export
updateHapticEffect : HapticEffect -> HapticEffectSpec -> IO (Either SDLError ())
updateHapticEffect (MkHapticEffect resource) spec = useResource "SDL_UpdateHapticEffect" resource $ \(p,id) =>
  let s = effectFields spec in
    check "SDL_UpdateHapticEffect" (prim__hapticUpdateEffect p id s.kind s.duration s.direction s.magnitude
      s.period s.attack s.fade s.large s.small)

||| Runs an owned effect for the supplied native iteration count.
|||
export
runHapticEffect : HapticEffect -> Bits32 -> IO (Either SDLError ())
runHapticEffect (MkHapticEffect resource) iterations = useResource "SDL_RunHapticEffect" resource $ \(p,id) =>
  check "SDL_RunHapticEffect" (prim__hapticRunEffect p id iterations)

||| Stops an owned effect.
|||
export
stopHapticEffect : HapticEffect -> IO (Either SDLError ())
stopHapticEffect (MkHapticEffect resource) = useResource "SDL_StopHapticEffect" resource $ \(p,id) =>
  check "SDL_StopHapticEffect" (prim__hapticStopEffect p id)

||| Queries whether an effect is playing. False may indicate lack of status support.
|||
export
hapticEffectPlaying : HapticEffect -> IO (Either SDLError Bool)
hapticEffectPlaying (MkHapticEffect resource) = useResource "SDL_GetHapticEffectStatus" resource $ \(p,id) =>
  boolQuery (prim__hapticStatusEffect p id)
