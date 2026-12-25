module SDL3.GPU

import Data.Bits
import Data.IORef
import SDL3.App
import SDL3.Error
import SDL3.Init
import SDL3.Pixels
import SDL3.Raw
import SDL3.Window
import SDL3.Internal.Resource
import SDL3.Internal.Device
import SDL3.Internal.Video
import public SDL3.GPU.Types

%default total

||| Owned GPU context with aliases invalidated when its scope exits.
|||
export
data GPUDevice : Type where
  MkGPUDevice : Resource AnyPtr -> IORef Bool -> GPUDevice

||| A live exclusive window claim nested inside both device and window scopes.
||| Its swapchain configuration records the last successful managed change.
|||
export
data GPUWindow : Type where
  MkGPUWindow : Resource (AnyPtr, AnyPtr) -> IORef GPUSwapchainConfig -> IORef Bool -> GPUWindow

||| A native texture format obtained from SDL, not an arbitrary integer.
|||
export
data GPUTextureFormat : Type where
  MkGPUTextureFormat : Bits32 -> GPUTextureFormat

||| Observes the native format value without permitting arbitrary construction.
|||
export
gpuTextureFormatCode : GPUTextureFormat -> Bits32
gpuTextureFormatCode (MkGPUTextureFormat value) = value

export
Eq GPUTextureFormat where
  MkGPUTextureFormat x == MkGPUTextureFormat y = x == y

export
Show GPUTextureFormat where
  show (MkGPUTextureFormat value) = show value

||| Resolves a named texture format through the native SDL headers.
|||
export
gpuTextureFormat : NamedGPUTextureFormat -> IO GPUTextureFormat
gpuTextureFormat format = MkGPUTextureFormat <$> primIO (prim__gpuTextureFormat (gpuTextureFormatTag format))

||| Resolves an individual shader format selector to a native bit.
|||
shaderTag : GPUShaderFormat -> Bits32
shaderTag GPUPrivate = 0
shaderTag GPUSPIRV = 1
shaderTag GPUDXBC = 2
shaderTag GPUDXIL = 3
shaderTag GPUMSL = 4
shaderTag GPUMetallib = 5

||| Combines shader format flags, ignoring duplicate selectors.
|||
export
gpuShaderFormatMask : List GPUShaderFormat -> IO GPUShaderFormats
gpuShaderFormatMask [] = pure (MkGPUShaderFormats 0)
gpuShaderFormatMask (format :: rest) = do
  flag <- primIO (prim__gpuShaderFormat (shaderTag format))
  MkGPUShaderFormats flags <- gpuShaderFormatMask rest
  pure (MkGPUShaderFormats (flag .|. flags))

||| Checks if the native shader flag is present in the returned mask.
|||
export
hasGPUShaderFormat : GPUShaderFormats -> GPUShaderFormat -> IO Bool
hasGPUShaderFormat (MkGPUShaderFormats flags) format = do
  bit <- primIO (prim__gpuShaderFormat (shaderTag format))
  pure (bit /= 0 && (flags .&. bit) == bit)

||| Maps the driver choice to a nullable-name selector for the C shim.
|||
driverArgs : GPUDriver -> (Bits32, String)
driverArgs GPUAutomatic = (1, "")
driverArgs (GPUNamed name) = (0, name)

||| Converts a boolean to the shim's explicit fixed-width ABI.
|||
boolArg : Bool -> Bits32
boolArg True = 1
boolArg False = 0

||| Checks that a device configuration advertises usable shader formats.
|||
validConfig : GPUDriver -> List GPUShaderFormat -> Bool
validConfig _ [] = False
validConfig GPUAutomatic _ = True
validConfig (GPUNamed name) _ = name /= ""

||| Lists compiled GPU backend names, not necessarily usable runtime backends.
|||
export
getGPUDrivers : IO (Either SDLError (List String))
getGPUDrivers = do
  main <- requireMainThread "SDL_GetNumGPUDrivers"
  case main of
    Left err => pure (Left err)
    Right () => do
      count <- checkedCount "SDL_GetNumGPUDrivers" prim__gpuDriverCount
      case count of
        Left err => pure (Left err)
        Right n => collectChecked n 0 $ \i =>
          checkedString "SDL_GetGPUDriver" (prim__gpuDriverName (cast i))

||| Probes GPU runtime support for a driver and advertised shader formats.
||| Unsupported configurations produce Right False.
|||
export
gpuSupportsShaderFormats : GPUDriver -> List GPUShaderFormat -> IO (Either SDLError Bool)
gpuSupportsShaderFormats driver formats =
  if not (validConfig driver formats)
     then pure (Left (MkSDLError "SDL_GPUSupportsShaderFormats" "Invalid GPU driver or empty shader format list"))
     else withSDL [SDL3.Init.Video] $ do
       MkGPUShaderFormats mask <- gpuShaderFormatMask formats
       let (automatic, name) = driverArgs driver
       boolQuery (prim__gpuSupportsShaderFormats mask automatic name)

||| Creates temporary properties for both device probing and creation.
|||
withGPUConfig : GPUDeviceConfig -> (Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUConfig config action =
  if not (validConfig config.driver config.shaderFormats)
     then pure (Left (MkSDLError "GPU configuration" "Invalid GPU driver or empty shader format list"))
     else do
       MkGPUShaderFormats formats <- gpuShaderFormatMask config.shaderFormats
       let (automatic, name) = driverArgs config.driver
       let features = config.features
       withResource
         (checkedId "GPU configuration" (\x => x)
           (prim__gpuCreateConfigProperties formats automatic name
             (boolArg config.debugMode) (boolArg config.preferLowPower) (boolArg config.verbose)
             (boolArg features.clipDistance) (boolArg features.depthClamping)
             (boolArg features.indirectFirstInstance) (boolArg features.anisotropy)))
         (primIO . prim__destroyProperties)
         (\r => useResource "GPU configuration" r action)

||| Probes runtime support for the exact GPU device configuration.
||| False is a capability result, not a managed resource acquisition failure.
|||
export
gpuSupportsConfig : GPUDeviceConfig -> IO (Either SDLError Bool)
gpuSupportsConfig config = withSDL [SDL3.Init.Video] $
  withGPUConfig config $ \props => boolQuery (prim__gpuSupportsProperties props)

||| Creates a device with its own video subsystem reference.
||| Configuration properties are released before the user action begins.
|||
export
withGPUDevice : GPUDeviceConfig -> (GPUDevice -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUDevice config action = withSDL [SDL3.Init.Video] $
  withResource
    (withGPUConfig config $ \props =>
      openNative "SDL_CreateGPUDeviceWithProperties" (prim__createGPUDeviceWithProperties props))
    (primIO . prim__destroyGPUDevice)
    (\resource => do
      recording <- newIORef False
      action (MkGPUDevice resource recording))

||| Unsafe interop bridge for synchronous operations on a live GPU device.
||| Never free or retain the pointer outside the device scope.
|||
export
unsafeWithGPUDevicePtr : String -> GPUDevice -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUDevicePtr op (MkGPUDevice resource _) = useResource op resource

||| Copies the selected SDL GPU backend name.
|||
export
getGPUDeviceDriver : GPUDevice -> IO (Either SDLError String)
getGPUDeviceDriver device = unsafeWithGPUDevicePtr "SDL_GetGPUDeviceDriver" device $ \p =>
  checkedString "SDL_GetGPUDeviceDriver" (prim__gpuDeviceDriver p)

||| Queries shader formats accepted by the live GPU context.
|||
export
getGPUDeviceShaderFormats : GPUDevice -> IO (Either SDLError GPUShaderFormats)
getGPUDeviceShaderFormats device = unsafeWithGPUDevicePtr "SDL_GetGPUShaderFormats" device $ \p =>
  Right . MkGPUShaderFormats <$> primIO (prim__gpuDeviceShaderFormats p)

||| Copies a device information property if present without owning its group.
|||
readGPUProperty : Bits32 -> Bits32 -> IO (Either SDLError (Maybe String))
readGPUProperty props tag = do
  key <- checkedString "GPU property key" (prim__gpuDevicePropertyKey tag)
  case key of
    Left err => pure (Left err)
    Right name => do
      present <- primIO (prim__hasProperty props name)
      if present == 0 then pure (Right Nothing)
         else map (map Just) (checkedString "GPU device property" (prim__getStringProperty props name))

||| Copies all standard SDL 3.4 GPU hardware and system driver properties.
|||
export
getGPUDeviceInfo : GPUDevice -> IO (Either SDLError GPUDeviceInfo)
getGPUDeviceInfo device = unsafeWithGPUDevicePtr "SDL_GetGPUDeviceProperties" device $ \p => do
  driver <- checkedString "SDL_GetGPUDeviceDriver" (prim__gpuDeviceDriver p)
  formats <- MkGPUShaderFormats <$> primIO (prim__gpuDeviceShaderFormats p)
  props <- primIO (prim__gpuDeviceProperties p)
  if props == 0 then Left <$> failure "SDL_GetGPUDeviceProperties"
     else do
       name <- readGPUProperty props 0
       driverName <- readGPUProperty props 1
       version <- readGPUProperty props 2
       info <- readGPUProperty props 3
       pure (MkGPUDeviceInfo <$> driver <*> Right formats <*> name <*> driverName <*> version <*> info)

||| Maps texture type selectors using the native GPU enum table.
|||
textureTypeTag : GPUTextureType -> Bits32
textureTypeTag GPUTexture2D = 0
textureTypeTag GPUTexture2DArray = 1
textureTypeTag GPUTexture3D = 2
textureTypeTag GPUTextureCube = 3
textureTypeTag GPUTextureCubeArray = 4

||| Maps individual texture usage selectors.
|||
usageTag : GPUTextureUsage -> Bits32
usageTag GPUSampler = 0
usageTag GPUColorTarget = 1
usageTag GPUDepthStencilTarget = 2
usageTag GPUGraphicsStorageRead = 3
usageTag GPUComputeStorageRead = 4
usageTag GPUComputeStorageWrite = 5
usageTag GPUComputeStorageReadWrite = 6

||| Combines native texture usage flags for a resource or capability query.
|||
export
gpuTextureUsageMask : List GPUTextureUsage -> IO Bits32
gpuTextureUsageMask [] = pure 0
gpuTextureUsageMask (usage :: rest) = do
  flag <- primIO (prim__gpuTextureUsage (usageTag usage))
  flags <- gpuTextureUsageMask rest
  pure (flag .|. flags)

||| Queries whether a format, dimensionality and nonempty usage set is supported.
|||
export
gpuTextureSupportsFormat : GPUDevice -> GPUTextureFormat -> GPUTextureType -> List GPUTextureUsage -> IO (Either SDLError Bool)
gpuTextureSupportsFormat device format kind usages =
  unsafeWithGPUDevicePtr "SDL_GPUTextureSupportsFormat" device $ \p =>
    if null usages then pure (Left (MkSDLError "SDL_GPUTextureSupportsFormat" "At least one usage is required"))
       else do
         nativeKind <- primIO (prim__gpuTextureType (textureTypeTag kind))
         flags <- gpuTextureUsageMask usages
         boolQuery (prim__gpuTextureSupportsFormat p (gpuTextureFormatCode format) nativeKind flags)

||| Resolves the native multisample enum, not the numeric sample count.
|||
sampleCountTag : GPUSampleCount -> Bits32
sampleCountTag GPUSamples1 = 0
sampleCountTag GPUSamples2 = 1
sampleCountTag GPUSamples4 = 2
sampleCountTag GPUSamples8 = 3

||| Checks whether a given texture format supports the selected sample count.
|||
export
gpuTextureSupportsSampleCount : GPUDevice -> GPUTextureFormat -> GPUSampleCount -> IO (Either SDLError Bool)
gpuTextureSupportsSampleCount device format samples =
  unsafeWithGPUDevicePtr "SDL_GPUTextureSupportsSampleCount" device $ \p => do
    count <- primIO (prim__gpuSampleCount (sampleCountTag samples))
    boolQuery (prim__gpuTextureSupportsSampleCount p (gpuTextureFormatCode format) count)

||| Queries the bytes per texel or compressed block independent of hardware.
|||
export
gpuTextureTexelBlockSize : GPUTextureFormat -> IO (Either SDLError Nat)
gpuTextureTexelBlockSize format = do
  size <- primIO (prim__gpuTextureTexelBlockSize (gpuTextureFormatCode format))
  if size == 0 then Left <$> failure "SDL_GPUTextureFormatTexelBlockSize"
     else pure (Right (cast size))

||| Maps a CPU pixel format to its native GPU texture equivalent when available.
|||
export
gpuTextureFormatFromPixelFormat : PixelFormat -> IO (Maybe GPUTextureFormat)
gpuTextureFormatFromPixelFormat (MkPixelFormat value) = do
  format <- primIO (prim__gpuTextureFormatFromPixelFormat value)
  pure (if format == 0 then Nothing else Just (MkGPUTextureFormat format))

||| Maps a GPU texture format to a CPU pixel format when available.
|||
export
pixelFormatFromGPUTextureFormat : GPUTextureFormat -> IO (Maybe PixelFormat)
pixelFormatFromGPUTextureFormat format = do
  value <- primIO (prim__pixelFormatFromGPUTextureFormat (gpuTextureFormatCode format))
  pure (if value == 0 then Nothing else Just (MkPixelFormat value))

||| Claims a live window exclusively for a live device until the action returns.
||| SDL initializes its swapchain to SDR and VSYNC.
|||
export
withGPUWindow : GPUDevice -> Window -> (GPUWindow -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUWindow device window action =
  unsafeWithGPUDevicePtr "SDL_ClaimWindowForGPUDevice" device $ \d =>
    unsafeWithWindowPtr "SDL_ClaimWindowForGPUDevice" window $ \w =>
      withResource
        (map (map (const (d, w))) (check "SDL_ClaimWindowForGPUDevice" (prim__claimGPUWindow d w)))
        (\(dev, win) => primIO (prim__releaseGPUWindow dev win))
        (\resource => do
          config <- newIORef defaultGPUSwapchainConfig
          recording <- newIORef False
          action (MkGPUWindow resource config recording))

||| Unsafe interop bridge for operations using a live matched device and window.
||| Do not release the claim, destroy either resource or retain native pointers.
|||
export
unsafeWithGPUWindowPtrs : String -> GPUWindow -> (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUWindowPtrs op (MkGPUWindow resource _ _) action =
  useResource op resource (\(device, window) => action device window)

||| Maps presentation modes using the stable shim selector table.
|||
presentTag : GPUPresentMode -> Bits32
presentTag GPUVSync = 0
presentTag GPUImmediate = 1
presentTag GPUMailbox = 2

||| Maps swapchain composition selectors.
|||
compositionTag : GPUSwapchainComposition -> Bits32
compositionTag GPUSDR = 0
compositionTag GPUSDRLinear = 1
compositionTag GPUHDRExtendedLinear = 2
compositionTag GPUHDR10ST2084 = 3

||| Queries whether the claimed window supports a presentation mode.
|||
export
gpuWindowSupportsPresentMode : GPUWindow -> GPUPresentMode -> IO (Either SDLError Bool)
gpuWindowSupportsPresentMode window mode =
  unsafeWithGPUWindowPtrs "SDL_WindowSupportsGPUPresentMode" window $ \d, w => do
    native <- primIO (prim__gpuPresentMode (presentTag mode))
    boolQuery (prim__gpuWindowSupportsPresentMode d w native)

||| Queries whether the claimed window supports a swapchain composition.
|||
export
gpuWindowSupportsComposition : GPUWindow -> GPUSwapchainComposition -> IO (Either SDLError Bool)
gpuWindowSupportsComposition window composition =
  unsafeWithGPUWindowPtrs "SDL_WindowSupportsGPUSwapchainComposition" window $ \d, w => do
    native <- primIO (prim__gpuSwapchainComposition (compositionTag composition))
    boolQuery (prim__gpuWindowSupportsComposition d w native)

||| Changes the swapchain configuration, recording only successful changes.
|||
export
setGPUSwapchainConfig : GPUWindow -> GPUSwapchainConfig -> IO (Either SDLError ())
setGPUSwapchainConfig claim@(MkGPUWindow _ ref recording) config =
  unsafeWithGPUWindowPtrs "SDL_SetGPUSwapchainParameters" claim $ \d, w => do
    busy <- readIORef recording
    if busy then pure (Left (MkSDLError "SDL_SetGPUSwapchainParameters" "A GPU frame is being recorded"))
      else do
        composition <- primIO (prim__gpuSwapchainComposition (compositionTag config.composition))
        mode <- primIO (prim__gpuPresentMode (presentTag config.presentMode))
        supportsComposition <- primIO (prim__gpuWindowSupportsComposition d w composition)
        supportsMode <- primIO (prim__gpuWindowSupportsPresentMode d w mode)
        if supportsComposition == 0 || supportsMode == 0
           then pure (Left (MkSDLError "SDL_SetGPUSwapchainParameters" "Unsupported composition or presentation mode"))
           else do
             result <- check "SDL_SetGPUSwapchainParameters" (prim__setGPUSwapchainParameters d w composition mode)
             case result of
               Left err => pure (Left err)
               Right () => do
                 writeIORef ref config
                 pure (Right ())

||| Returns the last successfully requested managed swapchain configuration.
||| This is not a native query and raw mutations can invalidate this snapshot.
|||
export
getGPUSwapchainConfig : GPUWindow -> IO (Either SDLError GPUSwapchainConfig)
getGPUSwapchainConfig claim@(MkGPUWindow _ ref _) =
  unsafeWithGPUWindowPtrs "swapchain configuration" claim $ \_, _ => Right <$> readIORef ref

||| Queries the native swapchain texture format without acquiring its texture.
|||
export
getGPUSwapchainTextureFormat : GPUWindow -> IO (Either SDLError GPUTextureFormat)
getGPUSwapchainTextureFormat claim =
  unsafeWithGPUWindowPtrs "SDL_GetGPUSwapchainTextureFormat" claim $ \d, w => do
    value <- primIO (prim__gpuSwapchainTextureFormat d w)
    if value == 0 then Left <$> failure "SDL_GetGPUSwapchainTextureFormat"
       else pure (Right (MkGPUTextureFormat value))

||| Changes the device-wide presentation latency limit.
||| SDL stalls and flushes the command queue while changing this limit.
|||
export
setGPUAllowedFramesInFlight : GPUDevice -> Nat -> IO (Either SDLError ())
setGPUAllowedFramesInFlight device@(MkGPUDevice _ recording) frames =
  unsafeWithGPUDevicePtr "SDL_SetGPUAllowedFramesInFlight" device $ \p => do
    busy <- readIORef recording
    if busy then pure (Left (MkSDLError "SDL_SetGPUAllowedFramesInFlight" "A command scope is active"))
      else if frames < 1 || frames > 3 then pure (Left (MkSDLError "SDL_SetGPUAllowedFramesInFlight" "Frame limit must be 1 through 3"))
       else check "SDL_SetGPUAllowedFramesInFlight" (prim__setGPUAllowedFramesInFlight p (cast frames))

||| Sets a frame limit using only the three valid choices.
|||
export
setGPUFrameLimit : GPUDevice -> GPUFrameLimit -> IO (Either SDLError ())
setGPUFrameLimit device GPUOneFrame = setGPUAllowedFramesInFlight device 1
setGPUFrameLimit device GPUTwoFrames = setGPUAllowedFramesInFlight device 2
setGPUFrameLimit device GPUThreeFrames = setGPUAllowedFramesInFlight device 3

||| Waits for all GPU work to complete.
|||
export
waitForGPUIdle : GPUDevice -> IO (Either SDLError ())
waitForGPUIdle device = unsafeWithGPUDevicePtr "SDL_WaitForGPUIdle" device $ \p =>
  check "SDL_WaitForGPUIdle" (prim__waitForGPUIdle p)

||| Waits for presenting command buffers associated with this claimed window.
|||
export
waitForGPUSwapchain : GPUWindow -> IO (Either SDLError ())
waitForGPUSwapchain window@(MkGPUWindow _ _ recording) =
  unsafeWithGPUWindowPtrs "SDL_WaitForGPUSwapchain" window $ \d, w => do
    busy <- readIORef recording
    if busy then pure (Left (MkSDLError "SDL_WaitForGPUSwapchain" "A frame is active"))
      else check "SDL_WaitForGPUSwapchain" (prim__waitForGPUSwapchain d w)

||| Collects the supported selectors and preserves structured query failures.
|||
supportedChoices : (a -> IO (Either SDLError Bool)) -> List a -> IO (Either SDLError (List a))
supportedChoices query [] = pure (Right [])
supportedChoices query (x :: xs) = do
  available <- query x
  case available of
    Left err => pure (Left err)
    Right yes => map (map (if yes then (x ::) else id)) (supportedChoices query xs)

||| Queries all public presentation modes and compositions of a live swapchain.
|||
export
getGPUSwapchainCapabilities : GPUWindow -> IO (Either SDLError GPUSwapchainCapabilities)
getGPUSwapchainCapabilities window = do
  modes <- supportedChoices (gpuWindowSupportsPresentMode window) [GPUVSync, GPUImmediate, GPUMailbox]
  compositions <- supportedChoices (gpuWindowSupportsComposition window)
    [GPUSDR, GPUSDRLinear, GPUHDRExtendedLinear, GPUHDR10ST2084]
  pure (MkGPUSwapchainCapabilities <$> modes <*> compositions)

||| Returns the window instance identifier used by SDL event snapshots.
|||
export
getGPUWindowID : GPUWindow -> IO (Either SDLError WindowID)
getGPUWindowID claim = unsafeWithGPUWindowPtrs "SDL_GetWindowID" claim $ \_, w =>
  checkedId "SDL_GetWindowID" MkWindowID (prim__windowId w)

||| Queries the claimed window's current pixel dimensions, not a texture extent.
|||
export
getGPUWindowPixelSize : GPUWindow -> IO (Either SDLError Size)
getGPUWindowPixelSize claim = unsafeWithGPUWindowPtrs "SDL_GetWindowSizeInPixels" claim $ \_, w =>
  withSnapshot "SDL_GetWindowSizeInPixels" (prim__windowPixelSize w) readSize

||| Resolves a typed texture dimensionality into its native enumeration.
|||
export
gpuTextureTypeCode : GPUTextureType -> IO Bits32
gpuTextureTypeCode kind = primIO (prim__gpuTextureType (textureTypeTag kind))

||| Resolves a typed multisample count into its native enumeration.
|||
export
gpuSampleCountCode : GPUSampleCount -> IO Bits32
gpuSampleCountCode count = primIO (prim__gpuSampleCount (sampleCountTag count))

||| Internal synchronous recording guard. Rejects nested command scopes.
||| The caller must finish or cancel native recording before returning.
|||
export
unsafeWithGPURecording : GPUDevice -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPURecording (MkGPUDevice resource recording) action =
  useResource "GPU command recording" resource $ \d => do
    busy <- readIORef recording
    if busy then pure (Left (MkSDLError "GPU command recording" "A command scope is already active"))
      else do
        writeIORef recording True
        result <- action d
        writeIORef recording False
        pure result

||| Internal exclusive window guard for a frame's acquire and submit sequence.
|||
export
unsafeWithGPUFrameWindow : GPUWindow -> (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUFrameWindow (MkGPUWindow resource _ recording) action =
  useResource "GPU frame" resource $ \(d, w) => do
    busy <- readIORef recording
    if busy then pure (Left (MkSDLError "GPU frame" "A frame is already active"))
      else do
        writeIORef recording True
        result <- action d w
        writeIORef recording False
        pure result
