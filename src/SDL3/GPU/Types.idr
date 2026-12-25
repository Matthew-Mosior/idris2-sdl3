module SDL3.GPU.Types

import public SDL3.GPU.Formats

%default total

||| A shader code format understood by the SDL 3.4 GPU API.
|||
public export
data GPUShaderFormat = GPUPrivate | GPUSPIRV | GPUDXBC | GPUDXIL | GPUMSL | GPUMetallib

||| Native shader format flags, retaining future unknown bits on queries.
|||
public export
record GPUShaderFormats where
  constructor MkGPUShaderFormats
  bits : Bits32

public export
Eq GPUShaderFormats where
  MkGPUShaderFormats x == MkGPUShaderFormats y = x == y

||| Selects an automatic or explicitly named compiled GPU backend.
|||
public export
data GPUDriver = GPUAutomatic | GPUNamed String

||| GPU features the application requires when creating a device.
||| Disabling a requirement may permit older hardware but limits later use.
|||
public export
record GPUFeatureRequirements where
  constructor MkGPUFeatureRequirements
  clipDistance : Bool
  depthClamping : Bool
  indirectFirstInstance : Bool
  anisotropy : Bool

||| SDL's default requirements for these optional GPU features.
|||
public export
defaultGPUFeatures : GPUFeatureRequirements
defaultGPUFeatures = MkGPUFeatureRequirements True True True True

||| Immutable options shared by runtime probing and device acquisition.
|||
public export
record GPUDeviceConfig where
  constructor MkGPUDeviceConfig
  driver : GPUDriver
  shaderFormats : List GPUShaderFormat
  debugMode : Bool
  preferLowPower : Bool
  verbose : Bool
  features : GPUFeatureRequirements

||| All public shader formats supported by SDL 3.4 across its backends.
||| Only advertise formats the application can actually provide.
|||
public export
portableGPUShaderFormats : List GPUShaderFormat
portableGPUShaderFormats = [GPUSPIRV, GPUDXBC, GPUDXIL, GPUMSL, GPUMetallib]

||| Default configuration with normal GPU validation and requirements.
|||
public export
defaultGPUDeviceConfig : List GPUShaderFormat -> GPUDeviceConfig
defaultGPUDeviceConfig formats =
  MkGPUDeviceConfig GPUAutomatic formats True False True defaultGPUFeatures

||| Copied GPU hardware and system driver information.
||| Optional strings are backend-dependent and not suitable for parsing.
|||
public export
record GPUDeviceInfo where
  constructor MkGPUDeviceInfo
  backend : String
  shaderFormats : GPUShaderFormats
  deviceName : Maybe String
  driverName : Maybe String
  driverVersion : Maybe String
  driverInfo : Maybe String

||| Texture dimensionality used in capability queries and resource creation.
|||
public export
data GPUTextureType = GPUTexture2D | GPUTexture2DArray | GPUTexture3D
                    | GPUTextureCube | GPUTextureCubeArray

||| Individual texture usage flags that can be combined for capability queries.
|||
public export
data GPUTextureUsage = GPUSampler | GPUColorTarget | GPUDepthStencilTarget
                     | GPUGraphicsStorageRead | GPUComputeStorageRead
                     | GPUComputeStorageWrite | GPUComputeStorageReadWrite

||| Supported multisample counts, including single-sample textures.
|||
public export
data GPUSampleCount = GPUSamples1 | GPUSamples2 | GPUSamples4 | GPUSamples8

||| Presentation scheduling for a claimed window.
|||
public export
data GPUPresentMode = GPUVSync | GPUImmediate | GPUMailbox

public export
Eq GPUPresentMode where
  GPUVSync == GPUVSync = True
  GPUImmediate == GPUImmediate = True
  GPUMailbox == GPUMailbox = True
  _ == _ = False

||| Swapchain color encoding and texture composition.
|||
public export
data GPUSwapchainComposition = GPUSDR | GPUSDRLinear | GPUHDRExtendedLinear | GPUHDR10ST2084

public export
Eq GPUSwapchainComposition where
  GPUSDR == GPUSDR = True
  GPUSDRLinear == GPUSDRLinear = True
  GPUHDRExtendedLinear == GPUHDRExtendedLinear = True
  GPUHDR10ST2084 == GPUHDR10ST2084 = True
  _ == _ = False

||| The requested swapchain composition and presentation mode.
|||
public export
record GPUSwapchainConfig where
  constructor MkGPUSwapchainConfig
  composition : GPUSwapchainComposition
  presentMode : GPUPresentMode

public export
Eq GPUSwapchainConfig where
  x == y = x.composition == y.composition && x.presentMode == y.presentMode

||| The configuration SDL assigns when claiming a window.
|||
public export
defaultGPUSwapchainConfig : GPUSwapchainConfig
defaultGPUSwapchainConfig = MkGPUSwapchainConfig GPUSDR GPUVSync

||| The three legal device-wide frame-in-flight limits.
|||
public export
data GPUFrameLimit = GPUOneFrame | GPUTwoFrames | GPUThreeFrames

||| A fresh snapshot of modes and compositions supported by a claimed window.
||| Individual support does not establish that every combination works.
|||
public export
record GPUSwapchainCapabilities where
  constructor MkGPUSwapchainCapabilities
  presentModes : List GPUPresentMode
  compositions : List GPUSwapchainComposition
