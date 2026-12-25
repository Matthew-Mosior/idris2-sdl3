module SDL3.Platform

import Data.Bits
import SDL3.App
import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Memory
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Raw
import SDL3.Window

%default total

||| An SDL-detected application sandbox, with future environments preserved as unknown.
|||
public export
data Sandbox = NoSandbox | UnknownContainer | FlatpakSandbox | SnapSandbox
             | MacOSSandbox | LomiriSandbox | UnknownSandbox

||| SDL's best-effort device classification.
|||
public export
data DeviceFormFactor = FormUnknown | FormDesktop | FormLaptop | FormPhone | FormTablet
                      | FormConsole | FormHandheld | FormWatch | FormTV | FormHeadset | FormCar

||| A native instruction-set feature available for SDL's current CPU.
|||
public export
data CPUFeature = CPUAltiVec | CPUMMX | CPUSSE | CPUSSE2 | CPUSSE3 | CPUSSE41
                | CPUSSE42 | CPUAVX | CPUAVX2 | CPUAVX512F | CPUARMSIMD | CPUNEON
                | CPULSX | CPULASX

||| Portable hardware information. Unknown or nonpositive native quantities are absent.
|||
public export
record CPUInfo where
  constructor MkCPUInfo
  logicalCores : Maybe Nat
  cacheLineBytes : Maybe Nat
  systemRAMMiB : Maybe Nat
  pageSizeBytes : Maybe Nat
  simdAlignmentBytes : Nat
  features : List CPUFeature

||| The native power supply status, independent of optional battery estimates.
|||
public export
data PowerState = PowerUnknown | OnBattery | NoBattery | BatteryCharging | BatteryCharged

||| Current power estimates copied from one native query.
|||
public export
record PowerInfo where
  constructor MkPowerInfo
  powerState : PowerState
  secondsRemaining : Maybe Nat
  batteryPercent : Maybe Nat

||| A language and optional country, copied from SDL's ordered locale preferences.
|||
public export
record PreferredLocale where
  constructor MkPreferredLocale
  language : String
  country : Maybe String

||| Clipboard text source. Primary selection is platform dependent.
|||
public export
data ClipboardSelection = SystemClipboard | PrimarySelection

||| Simple native dialog severity.
|||
public export
data MessageSeverity = MessageInformation | MessageWarning | MessageError

||| Android-specific paths. The external location may not be available.
|||
public export
data AndroidPath = AndroidInternal | AndroidExternal | AndroidCache

||| Snapshot of Android external storage availability.
|||
public export
record AndroidStorageAccess where
  constructor MkAndroidStorageAccess
  canRead : Bool
  canWrite : Bool

||| Restricts a platform operation to the SDL main thread.
|||
platformMain : String -> IO (Either SDLError a) -> IO (Either SDLError a)
platformMain op action = do
  main <- requireMainThread op
  case main of
    Left err => pure (Left err)
    Right () => action

||| Rejects embedded NUL characters before passing UTF-8 strings through C.
|||
export
validPlatformText : String -> Bool
validPlatformText text = not (elem '\0' (unpack text))

||| Copies the platform name without assuming a fixed list of operating systems.
|||
export
getPlatformName : IO (Either SDLError String)
getPlatformName = checkedString "SDL_GetPlatform" prim__platformName

||| Decodes a stable sandbox selector.
|||
decodeSandbox : Bits32 -> Sandbox
decodeSandbox 0 = NoSandbox
decodeSandbox 1 = UnknownContainer
decodeSandbox 2 = FlatpakSandbox
decodeSandbox 3 = SnapSandbox
decodeSandbox 4 = MacOSSandbox
decodeSandbox 5 = LomiriSandbox
decodeSandbox _ = UnknownSandbox

||| Queries SDL's sandbox detection.
|||
export
getSandbox : IO Sandbox
getSandbox = decodeSandbox <$> primIO prim__platformSandbox

||| Decodes a stable device classification.
|||
decodeForm : Bits32 -> DeviceFormFactor
decodeForm 1 = FormDesktop
decodeForm 2 = FormLaptop
decodeForm 3 = FormPhone
decodeForm 4 = FormTablet
decodeForm 5 = FormConsole
decodeForm 6 = FormHandheld
decodeForm 7 = FormWatch
decodeForm 8 = FormTV
decodeForm 9 = FormHeadset
decodeForm 10 = FormCar
decodeForm _ = FormUnknown

||| Queries device form factor. SDL 3.4 detects tablets and TVs only here.
|||
export
getDeviceFormFactor : IO DeviceFormFactor
getDeviceFormFactor = decodeForm <$> primIO prim__platformFormFactor

||| Maps a named CPU feature to a stable shim tag.
|||
featureTag : CPUFeature -> Bits32
featureTag CPUAltiVec = 0
featureTag CPUMMX = 1
featureTag CPUSSE = 2
featureTag CPUSSE2 = 3
featureTag CPUSSE3 = 4
featureTag CPUSSE41 = 5
featureTag CPUSSE42 = 6
featureTag CPUAVX = 7
featureTag CPUAVX2 = 8
featureTag CPUAVX512F = 9
featureTag CPUARMSIMD = 10
featureTag CPUNEON = 11
featureTag CPULSX = 12
featureTag CPULASX = 13

||| Queries availability of one CPU instruction set.
|||
export
hasCPUFeature : CPUFeature -> IO Bool
hasCPUFeature feature = (/= 0) <$> primIO (prim__cpuFeature (featureTag feature))

||| Collects the supported features from the finite supported set.
|||
collectFeatures : List CPUFeature -> IO (List CPUFeature)
collectFeatures [] = pure []
collectFeatures (feature :: rest) = do
  present <- hasCPUFeature feature
  others <- collectFeatures rest
  pure (if present then feature :: others else others)

||| Converts a positive native quantity to an optional natural number.
|||
positive : Int64 -> Maybe Nat
positive n = if n > 0 then Just (cast n) else Nothing

||| Queries CPU, memory and SIMD capabilities without a video or audio device.
|||
export
getCPUInfo : IO CPUInfo
getCPUInfo = do
  cores <- primIO prim__logicalCPUCores
  cacheLine <- primIO prim__cpuCacheLineSize
  ram <- primIO prim__systemRAM
  page <- primIO prim__systemPageSize
  alignment <- primIO prim__simdAlignment
  available <- collectFeatures [CPUAltiVec, CPUMMX, CPUSSE, CPUSSE2, CPUSSE3, CPUSSE41,
                 CPUSSE42, CPUAVX, CPUAVX2, CPUAVX512F, CPUARMSIMD, CPUNEON, CPULSX, CPULASX]
  pure (MkCPUInfo (positive cores) (positive cacheLine) (positive ram) (positive page) (cast alignment) available)

||| Normalizes native power supply tags.
|||
decodePower : Int64 -> PowerState
decodePower 1 = OnBattery
decodePower 2 = NoBattery
decodePower 3 = BatteryCharging
decodePower 4 = BatteryCharged
decodePower _ = PowerUnknown

||| Copies a power snapshot, distinguishing unknown estimates from zero.
|||
readPowerInfo : AnyPtr -> IO PowerInfo
readPowerInfo ptr = do
  state <- primIO (prim__snapshotInt ptr 0)
  seconds <- primIO (prim__snapshotInt ptr 1)
  percent <- primIO (prim__snapshotInt ptr 2)
  pure (MkPowerInfo (decodePower state)
         (if seconds >= 0 then Just (cast seconds) else Nothing)
         (if percent >= 0 && percent <= 100 then Just (cast percent) else Nothing))

||| Reads current battery/power details on the main thread. SDL's query is not thread safe.
|||
export
getPowerInfo : IO (Either SDLError PowerInfo)
getPowerInfo = platformMain "SDL_GetPowerInfo" $
  withSnapshot "SDL_GetPowerInfo" prim__platformPower readPowerInfo

||| Copies a single native locale, checking string allocation and optional country.
|||
readLocale : AnyPtr -> Bits32 -> IO (Either SDLError PreferredLocale)
readLocale ptr index = do
  lang <- checkedString "preferred locale language" (prim__platformLocaleLanguage ptr index)
  case lang of
    Left err => pure (Left err)
    Right language => do
      hasCountry <- primIO (prim__platformLocaleHasCountry ptr index)
      if hasCountry == 0 then pure (Right (MkPreferredLocale language Nothing))
         else map (map (MkPreferredLocale language . Just))
                  (checkedString "preferred locale country" (prim__platformLocaleCountry ptr index))

||| Copies preferred locales in the original order.
|||
readLocales : Nat -> Bits32 -> AnyPtr -> IO (Either SDLError (List PreferredLocale))
readLocales Z _ _ = pure (Right [])
readLocales (S remaining) index ptr = do
  entry <- readLocale ptr index
  case entry of
    Left err => pure (Left err)
    Right item => map (map (item ::)) (readLocales remaining (index + 1) ptr)

||| Obtains at most the given number of preferred locales, failing rather than truncating.
||| The native list is disposed of as a single SDL allocation.
|||
export
getPreferredLocalesWithin : Nat -> IO (Either SDLError (List PreferredLocale))
getPreferredLocalesWithin maximum =
  if maximum > 4096 then pure (Left (MkSDLError "SDL_GetPreferredLocales" "Locale limit exceeds 4096"))
     else withResource (openNative "SDL_GetPreferredLocales" (prim__platformLocales (cast maximum)))
            (\ptr => primIO (prim__platformLocalesFree ptr))
            (\resource => useResource "SDL_GetPreferredLocales" resource $ \ptr => do
              count <- primIO (prim__platformLocaleCount ptr)
              readLocales (cast count) 0 ptr)

||| Obtains the platform's preferred locale list within the default bound.
|||
export
getPreferredLocales : IO (Either SDLError (List PreferredLocale))
getPreferredLocales = getPreferredLocalesWithin 256

||| Opens a nonempty URL or URI via the platform handler, not a guarantee of delivery.
||| Only call this in response to an intended application action.
|||
export
openURL : String -> IO (Either SDLError ())
openURL url =
  if url == "" || not (validPlatformText url)
     then pure (Left (MkSDLError "SDL_OpenURL" "Expected nonempty URL without NUL bytes"))
     else platformMain "SDL_OpenURL" (check "SDL_OpenURL" (prim__platformOpenURL url))

||| Maps a clipboard selection into the shim selector.
|||
clipboardTag : ClipboardSelection -> Bits32
clipboardTag SystemClipboard = 0
clipboardTag PrimarySelection = 1

||| Replaces UTF-8 clipboard text. Empty text clears the selection.
||| Requires a live SDL video subsystem.
|||
export
setClipboardText : ClipboardSelection -> String -> IO (Either SDLError ())
setClipboardText selection value =
  if not (validPlatformText value)
     then pure (Left (MkSDLError "SDL_SetClipboardText" "Clipboard text contains a NUL byte"))
     else withVideoCheck "SDL_SetClipboardText" $
       check "SDL_SetClipboardText" (prim__platformClipboardSet (clipboardTag selection) value)

||| Copies clipboard text and releases the SDL-owned string.
|||
export
getClipboardText : ClipboardSelection -> IO (Either SDLError String)
getClipboardText selection = withVideoCheck "SDL_GetClipboardText" $
  checkedString "SDL_GetClipboardText" (prim__platformClipboardGet (clipboardTag selection))

||| Checks if the selected clipboard contains text.
|||
export
hasClipboardText : ClipboardSelection -> IO (Either SDLError Bool)
hasClipboardText selection = withVideoCheck "SDL_HasClipboardText" $
  boolQuery (prim__platformClipboardHas (clipboardTag selection))

||| Maps dialog severity to a native shim selector.
|||
severityTag : MessageSeverity -> Bits32
severityTag MessageInformation = 0
severityTag MessageWarning = 1
severityTag MessageError = 2

||| Shows a blocking native message box with an optional live parent window.
||| May be used before video initialization, but platform support can vary.
|||
export
showSimpleMessageBox : MessageSeverity -> String -> String -> Maybe Window -> IO (Either SDLError ())
showSimpleMessageBox severity title message parent =
  if not (validPlatformText title && validPlatformText message)
     then pure (Left (MkSDLError "SDL_ShowSimpleMessageBox" "Dialog text contains a NUL byte"))
     else platformMain "SDL_ShowSimpleMessageBox" $
       case parent of
         Nothing => check "SDL_ShowSimpleMessageBox"
                      (prim__platformMessageBox (severityTag severity) title message)
         Just window => unsafeWithWindowPtr "SDL_ShowSimpleMessageBox" window $ \ptr =>
           check "SDL_ShowSimpleMessageBox" (prim__platformWindowMessageBox (severityTag severity) title message ptr)

||| Whether Android-only APIs were compiled into the native shim.
|||
export
androidSupported : IO Bool
androidSupported = (/= 0) <$> primIO prim__platformAndroidSupported

||| Guards an Android-only query with an explicit unsupported-platform error.
|||
withAndroid : String -> IO (Either SDLError a) -> IO (Either SDLError a)
withAndroid op action = platformMain op $ do
  supported <- androidSupported
  if supported then action else pure (Left (MkSDLError op "Android integration is unavailable"))

||| Retrieves the Android API level, or a structured unsupported-platform error.
|||
export
getAndroidSDKVersion : IO (Either SDLError Nat)
getAndroidSDKVersion = withAndroid "SDL_GetAndroidSDKVersion" $
  checkedCount "SDL_GetAndroidSDKVersion" prim__platformAndroidSDK

||| Maps an Android path category to a stable native selector.
|||
androidPathTag : AndroidPath -> Bits32
androidPathTag AndroidInternal = 0
androidPathTag AndroidExternal = 1
androidPathTag AndroidCache = 2

||| Copies an Android app-specific storage path.
|||
export
getAndroidPath : AndroidPath -> IO (Either SDLError String)
getAndroidPath path = withAndroid "Android storage path" $
  checkedString "Android storage path" (prim__platformAndroidPath (androidPathTag path))

||| Reads the current external storage access bits on Android.
|||
export
getAndroidStorageAccess : IO (Either SDLError AndroidStorageAccess)
getAndroidStorageAccess = withAndroid "SDL_GetAndroidExternalStorageState" $ do
  flags <- primIO prim__platformAndroidStorage
  pure (Right (MkAndroidStorageAccess ((flags .&. 1) /= 0) ((flags .&. 2) /= 0)))
