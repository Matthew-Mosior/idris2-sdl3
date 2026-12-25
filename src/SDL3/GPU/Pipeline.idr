module SDL3.GPU.Pipeline

import Data.Bits
import Data.List
import Data.Maybe
import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Memory
import SDL3.Raw
import public SDL3.GPU.Resources

%default total

||| Graphics shader stage, also used as a type index.
|||
public export
data GPUShaderStage
  = GPUVertexStage
  | GPUFragmentStage

||| Maps a GPUShaderStage selector to its stable native shim tag.
|||
stageTag : GPUShaderStage -> Bits32
stageTag GPUVertexStage = 0
stageTag GPUFragmentStage = 1

||| Primitive assembly topology.
|||
public export
data GPUPrimitiveTopology
  = GPUTriangleList
  | GPUTriangleStrip
  | GPULineList
  | GPULineStrip
  | GPUPointList

||| Maps a GPUPrimitiveTopology selector to its stable native shim tag.
|||
primitiveTag : GPUPrimitiveTopology -> Bits32
primitiveTag GPUTriangleList = 0
primitiveTag GPUTriangleStrip = 1
primitiveTag GPULineList = 2
primitiveTag GPULineStrip = 3
primitiveTag GPUPointList = 4

||| Per-vertex or per-instance attribute addressing.
|||
public export
data GPUVertexInputRate
  = GPUPerVertex
  | GPUPerInstance

||| Maps a GPUVertexInputRate selector to its stable native shim tag.
|||
inputRateTag : GPUVertexInputRate -> Bits32
inputRateTag GPUPerVertex = 0
inputRateTag GPUPerInstance = 1

||| Native vertex attribute element formats.
|||
public export
data GPUVertexElementFormat
  = GPUInt
  | GPUInt2
  | GPUInt3
  | GPUInt4
  | GPUUInt
  | GPUUInt2
  | GPUUInt3
  | GPUUInt4
  | GPUFloat
  | GPUFloat2
  | GPUFloat3
  | GPUFloat4
  | GPUByte2
  | GPUByte4
  | GPUUByte2
  | GPUUByte4
  | GPUByte2Norm
  | GPUByte4Norm
  | GPUUByte2Norm
  | GPUUByte4Norm
  | GPUShort2
  | GPUShort4
  | GPUUShort2
  | GPUUShort4
  | GPUShort2Norm
  | GPUShort4Norm
  | GPUUShort2Norm
  | GPUUShort4Norm
  | GPUHalf2
  | GPUHalf4

||| Maps a GPUVertexElementFormat selector to its stable native shim tag.
|||
elementTag : GPUVertexElementFormat -> Bits32
elementTag GPUInt = 0
elementTag GPUInt2 = 1
elementTag GPUInt3 = 2
elementTag GPUInt4 = 3
elementTag GPUUInt = 4
elementTag GPUUInt2 = 5
elementTag GPUUInt3 = 6
elementTag GPUUInt4 = 7
elementTag GPUFloat = 8
elementTag GPUFloat2 = 9
elementTag GPUFloat3 = 10
elementTag GPUFloat4 = 11
elementTag GPUByte2 = 12
elementTag GPUByte4 = 13
elementTag GPUUByte2 = 14
elementTag GPUUByte4 = 15
elementTag GPUByte2Norm = 16
elementTag GPUByte4Norm = 17
elementTag GPUUByte2Norm = 18
elementTag GPUUByte4Norm = 19
elementTag GPUShort2 = 20
elementTag GPUShort4 = 21
elementTag GPUUShort2 = 22
elementTag GPUUShort4 = 23
elementTag GPUShort2Norm = 24
elementTag GPUShort4Norm = 25
elementTag GPUUShort2Norm = 26
elementTag GPUUShort4Norm = 27
elementTag GPUHalf2 = 28
elementTag GPUHalf4 = 29

||| Returns the byte width of one vertex attribute element.
|||
public export
gpuVertexElementBytes : GPUVertexElementFormat -> Nat
gpuVertexElementBytes GPUInt = 4
gpuVertexElementBytes GPUInt2 = 8
gpuVertexElementBytes GPUInt3 = 12
gpuVertexElementBytes GPUInt4 = 16
gpuVertexElementBytes GPUUInt = 4
gpuVertexElementBytes GPUUInt2 = 8
gpuVertexElementBytes GPUUInt3 = 12
gpuVertexElementBytes GPUUInt4 = 16
gpuVertexElementBytes GPUFloat = 4
gpuVertexElementBytes GPUFloat2 = 8
gpuVertexElementBytes GPUFloat3 = 12
gpuVertexElementBytes GPUFloat4 = 16
gpuVertexElementBytes GPUByte2 = 2
gpuVertexElementBytes GPUByte4 = 4
gpuVertexElementBytes GPUUByte2 = 2
gpuVertexElementBytes GPUUByte4 = 4
gpuVertexElementBytes GPUByte2Norm = 2
gpuVertexElementBytes GPUByte4Norm = 4
gpuVertexElementBytes GPUUByte2Norm = 2
gpuVertexElementBytes GPUUByte4Norm = 4
gpuVertexElementBytes GPUShort2 = 4
gpuVertexElementBytes GPUShort4 = 8
gpuVertexElementBytes GPUUShort2 = 4
gpuVertexElementBytes GPUUShort4 = 8
gpuVertexElementBytes GPUShort2Norm = 4
gpuVertexElementBytes GPUShort4Norm = 8
gpuVertexElementBytes GPUUShort2Norm = 4
gpuVertexElementBytes GPUUShort4Norm = 8
gpuVertexElementBytes GPUHalf2 = 4
gpuVertexElementBytes GPUHalf4 = 8

||| Polygon fill or wireframe rasterization.
|||
public export
data GPUFillMode
  = GPUFill
  | GPUWireframe

||| Maps a GPUFillMode selector to its stable native shim tag.
|||
fillTag : GPUFillMode -> Bits32
fillTag GPUFill = 0
fillTag GPUWireframe = 1

||| Face culling selection.
|||
public export
data GPUCullMode
  = GPUCullNone
  | GPUCullFront
  | GPUCullBack

||| Maps a GPUCullMode selector to its stable native shim tag.
|||
cullTag : GPUCullMode -> Bits32
cullTag GPUCullNone = 0
cullTag GPUCullFront = 1
cullTag GPUCullBack = 2

||| Winding used to identify front-facing triangles.
|||
public export
data GPUFrontFace
  = GPUCounterClockwise
  | GPUClockwise

||| Maps a GPUFrontFace selector to its stable native shim tag.
|||
faceTag : GPUFrontFace -> Bits32
faceTag GPUCounterClockwise = 0
faceTag GPUClockwise = 1

||| Source or destination blend factor.
|||
public export
data GPUBlendFactor
  = GPUBlendZero
  | GPUBlendOne
  | GPUBlendSrcColor
  | GPUBlendOneMinusSrcColor
  | GPUBlendDstColor
  | GPUBlendOneMinusDstColor
  | GPUBlendSrcAlpha
  | GPUBlendOneMinusSrcAlpha
  | GPUBlendDstAlpha
  | GPUBlendOneMinusDstAlpha
  | GPUBlendConstantColor
  | GPUBlendOneMinusConstantColor
  | GPUBlendSrcAlphaSaturate

||| Maps a GPUBlendFactor selector to its stable native shim tag.
|||
blendFactorTag : GPUBlendFactor -> Bits32
blendFactorTag GPUBlendZero = 0
blendFactorTag GPUBlendOne = 1
blendFactorTag GPUBlendSrcColor = 2
blendFactorTag GPUBlendOneMinusSrcColor = 3
blendFactorTag GPUBlendDstColor = 4
blendFactorTag GPUBlendOneMinusDstColor = 5
blendFactorTag GPUBlendSrcAlpha = 6
blendFactorTag GPUBlendOneMinusSrcAlpha = 7
blendFactorTag GPUBlendDstAlpha = 8
blendFactorTag GPUBlendOneMinusDstAlpha = 9
blendFactorTag GPUBlendConstantColor = 10
blendFactorTag GPUBlendOneMinusConstantColor = 11
blendFactorTag GPUBlendSrcAlphaSaturate = 12

||| Color or alpha blend operation.
|||
public export
data GPUBlendOp
  = GPUBlendAdd
  | GPUBlendSubtract
  | GPUBlendReverseSubtract
  | GPUBlendMin
  | GPUBlendMax

||| Maps a GPUBlendOp selector to its stable native shim tag.
|||
blendOpTag : GPUBlendOp -> Bits32
blendOpTag GPUBlendAdd = 0
blendOpTag GPUBlendSubtract = 1
blendOpTag GPUBlendReverseSubtract = 2
blendOpTag GPUBlendMin = 3
blendOpTag GPUBlendMax = 4

||| One component of a color write mask.
|||
public export
data GPUColorComponent
  = GPUWriteRed
  | GPUWriteGreen
  | GPUWriteBlue
  | GPUWriteAlpha

||| Maps a GPUColorComponent selector to its stable native shim tag.
|||
componentTag : GPUColorComponent -> Bits32
componentTag GPUWriteRed = 0
componentTag GPUWriteGreen = 1
componentTag GPUWriteBlue = 2
componentTag GPUWriteAlpha = 3

||| Stencil value update operation.
|||
public export
data GPUStencilOp
  = GPUStencilKeep
  | GPUStencilZero
  | GPUStencilReplace
  | GPUStencilIncrementClamp
  | GPUStencilDecrementClamp
  | GPUStencilInvert
  | GPUStencilIncrementWrap
  | GPUStencilDecrementWrap

||| Maps a GPUStencilOp selector to its stable native shim tag.
|||
stencilTag : GPUStencilOp -> Bits32
stencilTag GPUStencilKeep = 0
stencilTag GPUStencilZero = 1
stencilTag GPUStencilReplace = 2
stencilTag GPUStencilIncrementClamp = 3
stencilTag GPUStencilDecrementClamp = 4
stencilTag GPUStencilInvert = 5
stencilTag GPUStencilIncrementWrap = 6
stencilTag GPUStencilDecrementWrap = 7

||| Resource counts per shader stage, declared by the caller to match the code.
|||
public export
record GPUShaderLayout where
  constructor MkGPUShaderLayout
  samplers : Nat
  storageTextures : Nat
  storageBuffers : Nat
  uniformBuffers : Nat

||| Layout for shaders with no external resources.
|||
public export
emptyGPUShaderLayout : GPUShaderLayout
emptyGPUShaderLayout = MkGPUShaderLayout 0 0 0 0

||| Code format, entry point and resource layout shared by both shader stages.
|||
public export
record GPUShaderConfig where
  constructor MkGPUShaderConfig
  format : GPUShaderFormat
  entryPoint : String
  layout : GPUShaderLayout

||| A scoped graphics shader indexed by its stage.
|||
export
data GPUShader : GPUShaderStage -> Type where
  MkGPUShader : Resource (AnyPtr, AnyPtr) -> GPUShaderConfig -> GPUShader stage

||| Checks conservative resource limits and a nonempty C-compatible entry point.
|||
export
validGPUShaderConfig : Nat -> GPUShaderConfig -> Bool
validGPUShaderConfig bytes config =
  validGPUSize bytes && config.entryPoint /= "" &&
  not (elem '\0' (unpack config.entryPoint)) &&
  config.layout.samplers <= 16 && config.layout.storageTextures <= 8 &&
  config.layout.storageBuffers <= 8 && config.layout.uniformBuffers <= 4 &&
  case config.format of
    GPUPrivate => False
    GPUSPIRV => mod (the Integer (cast bytes)) 4 == 0
    _ => True

||| Returns a structured validation failure.
|||
invalid : String -> String -> IO (Either SDLError a)
invalid op message = pure (Left (MkSDLError op message))

||| Converts an Idris Boolean to the native shim ABI.
|||
flag : Bool -> Bits32
flag True = 1
flag False = 0

||| Sequences fallible operations, returning the first error unchanged.
|||
thenResult : IO (Either SDLError a) -> (a -> IO (Either SDLError b)) -> IO (Either SDLError b)
thenResult operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Creates a device-owned shader from a scoped native byte buffer.
||| The byte buffer is borrowed only for SDL_CreateGPUShader.
|||
export
withGPUShader : {n : Nat} -> GPUDevice -> (stage : GPUShaderStage) ->
                GPUShaderConfig -> ByteBuffer n ->
                (GPUShader stage -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUShader device stage config code action =
  if not (validGPUShaderConfig n config)
     then invalid "SDL_CreateGPUShader" "Invalid shader code size, entry point or resource layout"
     else unsafeWithGPUDevicePtr "SDL_CreateGPUShader" device $ \d =>
       thenResult (getGPUDeviceShaderFormats device) $ \formats => do
         supported <- hasGPUShaderFormat formats config.format
         if not supported then invalid "SDL_CreateGPUShader" "Shader format is unsupported by this device"
           else do
             nativeStage <- primIO (prim__gpuShaderStage (stageTag stage))
             MkGPUShaderFormats nativeFormat <- gpuShaderFormatMask [config.format]
             let layout = config.layout
             let acquire = unsafeWithBufferPtr "SDL_CreateGPUShader" code $ \p =>
                   openNative "SDL_CreateGPUShader" (prim__createGPUShader d p (cast n)
                     config.entryPoint nativeFormat nativeStage (cast layout.samplers)
                     (cast layout.storageTextures) (cast layout.storageBuffers) (cast layout.uniformBuffers))
             withResource (map (map (\p => (d, p))) acquire)
               (\(owner, shader) => primIO (prim__releaseGPUShader owner shader))
               (\resource => action (MkGPUShader resource config))

||| Writes a validated finite shader byte list into its native temporary buffer.
|||
writeCode : AnyPtr -> Bits64 -> List Bits8 -> IO ()
writeCode _ _ [] = pure ()
writeCode ptr offset (byte :: rest) = do
  primIO (prim__writeByte ptr offset byte)
  writeCode ptr (offset + 1) rest

||| Convenience shader constructor from a list of bytes.
|||
export
withGPUShaderBytes : GPUDevice -> (stage : GPUShaderStage) -> GPUShaderConfig ->
                     List Bits8 -> (GPUShader stage -> IO (Either SDLError a)) ->
                     IO (Either SDLError a)
withGPUShaderBytes device stage config code action =
  if not (validGPUShaderConfig (length code) config)
     then invalid "SDL_CreateGPUShader" "Invalid shader bytes or metadata"
     else withBytes (length code) $ \bytes =>
       thenResult (unsafeWithBufferPtr "shader code" bytes $ \ptr => do
         writeCode ptr 0 code
         pure (Right ())) $ \_ =>
           withGPUShader device stage config bytes action

||| Creates an MSL shader from ASCII source without silently truncating Unicode.
||| Binary code and UTF-8 bytes can use withGPUShaderBytes directly.
|||
export
withGPUMSLShader : GPUDevice -> (stage : GPUShaderStage) -> String -> GPUShaderLayout ->
                   String -> (GPUShader stage -> IO (Either SDLError a)) ->
                   IO (Either SDLError a)
withGPUMSLShader device stage entry layout source action =
  let chars = unpack source in
  if any (\c => ord c == 0 || ord c > 127) chars
     then invalid "SDL_CreateGPUShader" "Expected non-NUL ASCII MSL source"
     else withGPUShaderBytes device stage (MkGPUShaderConfig GPUMSL entry layout)
            (map (cast . ord) chars) action

||| Returns the immutable declaration of a live shader.
|||
export
getGPUShaderConfig : GPUShader stage -> IO (Either SDLError GPUShaderConfig)
getGPUShaderConfig (MkGPUShader resource config) =
  useResource "GPU shader configuration" resource (\_ => pure (Right config))

||| Unsafe synchronous bridge to the device and live shader pointers.
|||
export
unsafeWithGPUShaderPtr : String -> GPUShader stage ->
                         (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUShaderPtr op (MkGPUShader resource _) action =
  useResource op resource (\(d, p) => action d p)

||| Description of a single vertex buffer binding.
|||
public export
record GPUVertexBufferLayout where
  constructor MkGPUVertexBufferLayout
  slot : Nat
  pitch : Nat
  rate : GPUVertexInputRate

||| An attribute linked to a buffer binding by slot.
|||
public export
record GPUVertexAttribute where
  constructor MkGPUVertexAttribute
  location : Nat
  bufferSlot : Nat
  element : GPUVertexElementFormat
  offset : Nat

||| Vertex input description, including an empty layout for vertex-ID shaders.
|||
public export
record GPUVertexLayout where
  constructor MkGPUVertexLayout
  buffers : List GPUVertexBufferLayout
  attributes : List GPUVertexAttribute

||| Empty vertex input description.
|||
public export
emptyGPUVertexLayout : GPUVertexLayout
emptyGPUVertexLayout = MkGPUVertexLayout [] []

||| Tests that all binding indices are unique.
|||
unique : List Nat -> Bool
unique [] = True
unique (x :: xs) = not (elem x xs) && unique xs

||| Validates slot/location limits, uniqueness and attribute footprint.
||| The conservative portable limit is 16 bindings and 16 attributes.
|||
export
validGPUVertexLayout : GPUVertexLayout -> Bool
validGPUVertexLayout layout =
  length layout.buffers <= 16 && length layout.attributes <= 16 &&
  unique (map slot layout.buffers) && unique (map location layout.attributes) &&
  all (\b => b.slot < 16 && validGPUSize b.pitch) layout.buffers &&
  all validAttribute layout.attributes
  where
    validAttribute : GPUVertexAttribute -> Bool
    validAttribute a =
      a.location < 16 &&
      any (\b => b.slot == a.bufferSlot && a.offset + gpuVertexElementBytes a.element <= b.pitch)
        layout.buffers

||| Independent RGB and alpha blend factors and operations.
|||
public export
record GPUBlendState where
  constructor MkGPUBlendState
  sourceColor : GPUBlendFactor
  destinationColor : GPUBlendFactor
  colorOperation : GPUBlendOp
  sourceAlpha : GPUBlendFactor
  destinationAlpha : GPUBlendFactor
  alphaOperation : GPUBlendOp

||| Conventional non-premultiplied source-alpha blending.
|||
public export
alphaGPUBlend : GPUBlendState
alphaGPUBlend = MkGPUBlendState GPUBlendSrcAlpha GPUBlendOneMinusSrcAlpha GPUBlendAdd
  GPUBlendOne GPUBlendOneMinusSrcAlpha GPUBlendAdd

||| Color target format, optional blending and optional component mask.
||| Nothing means all components, Just [] disables all writes.
|||
public export
record GPUColorTargetConfig where
  constructor MkGPUColorTargetConfig
  format : GPUTextureFormat
  blend : Maybe GPUBlendState
  writeMask : Maybe (List GPUColorComponent)

||| An opaque color target with all component writes enabled.
|||
public export
opaqueGPUColorTarget : GPUTextureFormat -> GPUColorTargetConfig
opaqueGPUColorTarget format = MkGPUColorTargetConfig format Nothing Nothing

||| Depth bias parameters in native GPU floating-point units.
|||
public export
record GPUDepthBias where
  constructor MkGPUDepthBias
  constantFactor : Double
  clamp : Double
  slopeFactor : Double

||| Rasterizer state, including optional depth bias and depth clipping.
|||
public export
record GPURasterizerConfig where
  constructor MkGPURasterizerConfig
  fillMode : GPUFillMode
  cullMode : GPUCullMode
  frontFace : GPUFrontFace
  depthBias : Maybe GPUDepthBias
  depthClip : Bool

||| Filled triangles, no culling or bias, and depth clipping enabled.
|||
public export
defaultGPURasterizerConfig : GPURasterizerConfig
defaultGPURasterizerConfig = MkGPURasterizerConfig GPUFill GPUCullNone GPUCounterClockwise Nothing True

||| Single stencil face operations and comparison.
|||
public export
record GPUStencilFace where
  constructor MkGPUStencilFace
  failOperation : GPUStencilOp
  passOperation : GPUStencilOp
  depthFailOperation : GPUStencilOp
  comparison : GPUCompareOp

||| Keep existing stencil values and always pass comparison.
|||
public export
defaultGPUStencilFace : GPUStencilFace
defaultGPUStencilFace = MkGPUStencilFace GPUStencilKeep GPUStencilKeep GPUStencilKeep GPUCompareAlways

||| Front/back stencil operations and comparison/write masks.
|||
public export
record GPUStencilConfig where
  constructor MkGPUStencilConfig
  front : GPUStencilFace
  back : GPUStencilFace
  compareMask : Bits8
  writeMask : Bits8

||| Optional depth testing and writing against a depth/stencil target.
|||
public export
record GPUDepthTest where
  constructor MkGPUDepthTest
  comparison : GPUCompareOp
  writeDepth : Bool

||| Target format with optional depth and stencil tests.
|||
public export
record GPUDepthStencilConfig where
  constructor MkGPUDepthStencilConfig
  format : GPUTextureFormat
  depth : Maybe GPUDepthTest
  stencil : Maybe GPUStencilConfig

||| Complete immutable graphics pipeline state.
|||
public export
record GPUGraphicsPipelineConfig where
  constructor MkGPUGraphicsPipelineConfig
  vertices : GPUVertexLayout
  topology : GPUPrimitiveTopology
  rasterizer : GPURasterizerConfig
  samples : GPUSampleCount
  alphaToCoverage : Bool
  colors : List GPUColorTargetConfig
  depthStencil : Maybe GPUDepthStencilConfig

||| Default pipeline with triangle lists, one opaque color target and no depth.
|||
public export
defaultGPUGraphicsPipelineConfig : GPUTextureFormat -> GPUGraphicsPipelineConfig
defaultGPUGraphicsPipelineConfig format =
  MkGPUGraphicsPipelineConfig emptyGPUVertexLayout GPUTriangleList defaultGPURasterizerConfig
    GPUSamples1 False [opaqueGPUColorTarget format] Nothing

||| Validates descriptor counts and target presence before entering native code.
|||
export
validGPUGraphicsPipelineConfig : GPUGraphicsPipelineConfig -> Bool
validGPUGraphicsPipelineConfig config =
  validGPUVertexLayout config.vertices && length config.colors <= 4 &&
  (not (null config.colors) || isJust config.depthStencil) &&
  (not config.alphaToCoverage ||
    (not (null config.colors) && case config.samples of
      GPUSamples1 => False
      _ => True))

||| A scoped pipeline and its immutable managed creation description.
|||
export
data GPUGraphicsPipeline : Type where
  MkGPUGraphicsPipeline : Resource (AnyPtr, AnyPtr) -> GPUGraphicsPipelineConfig -> GPUShaderLayout -> GPUShaderLayout -> GPUGraphicsPipeline

||| Resolves a deduplicated color write mask against native constants.
|||
export
gpuColorWriteMask : List GPUColorComponent -> IO Bits32
gpuColorWriteMask [] = pure 0
gpuColorWriteMask (c :: cs) = do
  bit <- primIO (prim__gpuColorComponent (componentTag c))
  rest <- gpuColorWriteMask cs
  pure (bit .|. rest)

||| Checks render target format and native sample count compatibility.
|||
checkTarget : GPUDevice -> GPUTextureFormat -> GPUTextureUsage -> GPUSampleCount ->
              IO (Either SDLError ())
checkTarget device format usage samples =
  thenResult (gpuTextureSupportsFormat device format GPUTexture2D [usage]) $ \supported =>
    if not supported then invalid "SDL_CreateGPUGraphicsPipeline" "Unsupported attachment format"
      else thenResult (gpuTextureSupportsSampleCount device format samples) $ \sampled =>
        if sampled then pure (Right ())
          else invalid "SDL_CreateGPUGraphicsPipeline" "Unsupported attachment sample count"

||| Checks all color attachments in their declared order.
|||
checkColors : GPUDevice -> GPUSampleCount -> List GPUColorTargetConfig -> IO (Either SDLError ())
checkColors _ _ [] = pure (Right ())
checkColors device samples (c :: cs) =
  thenResult (checkTarget device c.format GPUColorTarget samples) $ \_ =>
    checkColors device samples cs

||| Checks depth/stencil capabilities, including the presence of stencil bits.
|||
checkDepth : GPUDevice -> GPUSampleCount -> Maybe GPUDepthStencilConfig -> IO (Either SDLError ())
checkDepth _ _ Nothing = pure (Right ())
checkDepth device samples (Just depth) =
  thenResult (checkTarget device depth.format GPUDepthStencilTarget samples) $ \_ => do
    stencil <- primIO (prim__gpuStencilFormat (gpuTextureFormatCode depth.format))
    if isJust depth.stencil && stencil == 0
       then invalid "SDL_CreateGPUGraphicsPipeline" "Stencil requires a stencil attachment format"
       else pure (Right ())

||| Marshals validated vertex binding descriptions.
|||
addBuffers : AnyPtr -> List GPUVertexBufferLayout -> IO (Either SDLError ())
addBuffers _ [] = pure (Right ())
addBuffers ptr (b :: bs) = do
  rate <- primIO (prim__gpuVertexInputRate (inputRateTag b.rate))
  thenResult (check "GPU pipeline vertex buffer" (prim__gpuPipelineAddVertexBuffer ptr (cast b.slot) (cast b.pitch) rate)) $ \_ =>
    addBuffers ptr bs

||| Marshals validated vertex attribute descriptions.
|||
addAttributes : AnyPtr -> List GPUVertexAttribute -> IO (Either SDLError ())
addAttributes _ [] = pure (Right ())
addAttributes ptr (a :: as) = do
  element <- primIO (prim__gpuVertexElementFormat (elementTag a.element))
  thenResult (check "GPU pipeline vertex attribute" (prim__gpuPipelineAddAttribute ptr (cast a.location) (cast a.bufferSlot) element (cast a.offset))) $ \_ =>
    addAttributes ptr as

||| Marshals color target state, including explicit zero write masks.
|||
addColors : AnyPtr -> List GPUColorTargetConfig -> IO (Either SDLError ())
addColors _ [] = pure (Right ())
addColors ptr (c :: cs) = do
  let b = fromMaybe (MkGPUBlendState GPUBlendOne GPUBlendZero GPUBlendAdd GPUBlendOne GPUBlendZero GPUBlendAdd) c.blend
  sc <- primIO (prim__gpuBlendFactor (blendFactorTag b.sourceColor))
  dc <- primIO (prim__gpuBlendFactor (blendFactorTag b.destinationColor))
  cop <- primIO (prim__gpuBlendOp (blendOpTag b.colorOperation))
  sa <- primIO (prim__gpuBlendFactor (blendFactorTag b.sourceAlpha))
  da <- primIO (prim__gpuBlendFactor (blendFactorTag b.destinationAlpha))
  aop <- primIO (prim__gpuBlendOp (blendOpTag b.alphaOperation))
  mask <- gpuColorWriteMask (fromMaybe [] c.writeMask)
  thenResult (check "GPU pipeline color target" (prim__gpuPipelineAddColorTarget ptr (gpuTextureFormatCode c.format)
    sc dc cop sa da aop (flag (isJust c.blend)) mask (flag (isJust c.writeMask)))) $ \_ =>
      addColors ptr cs

||| Marshals topology and rasterizer options through native enum selectors.
|||
setRasterizer : AnyPtr -> GPUPrimitiveTopology -> GPURasterizerConfig -> IO (Either SDLError ())
setRasterizer ptr topology r = do
  primitive <- primIO (prim__gpuPrimitiveType (primitiveTag topology))
  fill <- primIO (prim__gpuFillMode (fillTag r.fillMode))
  cull <- primIO (prim__gpuCullMode (cullTag r.cullMode))
  face <- primIO (prim__gpuFrontFace (faceTag r.frontFace))
  let b = fromMaybe (MkGPUDepthBias 0 0 0) r.depthBias
  check "GPU pipeline rasterizer" (prim__gpuPipelineRasterizer ptr primitive fill cull face
    b.constantFactor b.clamp b.slopeFactor (flag (isJust r.depthBias)) (flag r.depthClip))

||| Marshals one stencil face.
|||
setStencilFace : AnyPtr -> Bool -> GPUStencilFace -> IO ()
setStencilFace ptr front s = do
  fail <- primIO (prim__gpuStencilOp (stencilTag s.failOperation))
  pass <- primIO (prim__gpuStencilOp (stencilTag s.passOperation))
  depthFail <- primIO (prim__gpuStencilOp (stencilTag s.depthFailOperation))
  comparison <- gpuCompareOpCode s.comparison
  primIO (prim__gpuPipelineStencilFace ptr (flag front) fail pass depthFail comparison)

||| Marshals optional depth/stencil state with fully initialized disabled defaults.
|||
setDepth : AnyPtr -> Maybe GPUDepthStencilConfig -> IO (Either SDLError ())
setDepth ptr config = do
  let format = maybe 0 (gpuTextureFormatCode . format) config
  let depthTest = config >>= depth
  let stencilTest = config >>= stencil
  let stencilState = fromMaybe (MkGPUStencilConfig defaultGPUStencilFace defaultGPUStencilFace 255 255) stencilTest
  comparison <- gpuCompareOpCode (maybe GPUCompareAlways comparison depthTest)
  thenResult (check "GPU pipeline depth stencil" (prim__gpuPipelineDepthStencil ptr format (flag (isJust config))
    comparison (flag (isJust depthTest)) (flag (maybe False writeDepth depthTest)) (flag (isJust stencilTest))
    stencilState.compareMask stencilState.writeMask)) $ \_ => do
      setStencilFace ptr True stencilState.front
      setStencilFace ptr False stencilState.back
      pure (Right ())

||| Marshals one complete native descriptor, stopping at the first failure.
|||
marshalPipeline : AnyPtr -> GPUGraphicsPipelineConfig -> IO (Either SDLError ())
marshalPipeline ptr config =
  thenResult (addBuffers ptr config.vertices.buffers) $ \_ =>
    thenResult (addAttributes ptr config.vertices.attributes) $ \_ =>
      thenResult (addColors ptr config.colors) $ \_ =>
        thenResult (setRasterizer ptr config.topology config.rasterizer) $ \_ => do
          samples <- gpuSampleCountCode config.samples
          primIO (prim__gpuPipelineMultisample ptr samples (flag config.alphaToCoverage))
          setDepth ptr config.depthStencil

||| Acquires a native pipeline using a temporary owned descriptor.
||| The descriptor is always released before the pipeline callback begins.
|||
acquirePipeline : AnyPtr -> AnyPtr -> AnyPtr -> GPUGraphicsPipelineConfig ->
                  IO (Either SDLError AnyPtr)
acquirePipeline device vertex fragment config =
  withResource (openNative "GPU pipeline descriptor" prim__newGPUPipelineInfo)
    (\p => primIO (prim__free p)) $ \resource =>
      useResource "GPU pipeline descriptor" resource $ \ptr =>
        thenResult (marshalPipeline ptr config) $ \_ =>
          openNative "SDL_CreateGPUGraphicsPipeline" (prim__createGPUGraphicsPipeline device vertex fragment ptr)

||| Creates a pipeline from two live, stage-correct shaders owned by the same device.
||| The scoped result contains no retained temporary descriptor pointers.
|||
export
withGPUGraphicsPipeline : GPUDevice -> GPUShader GPUVertexStage -> GPUShader GPUFragmentStage ->
                          GPUGraphicsPipelineConfig ->
                          (GPUGraphicsPipeline -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUGraphicsPipeline device vertex@(MkGPUShader _ vs) fragment@(MkGPUShader _ fs) config action =
  if not (validGPUGraphicsPipelineConfig config)
     then invalid "SDL_CreateGPUGraphicsPipeline" "Invalid vertex layout, target count or multisample state"
     else unsafeWithGPUDevicePtr "SDL_CreateGPUGraphicsPipeline" device $ \d =>
       unsafeWithGPUShaderPtr "SDL_CreateGPUGraphicsPipeline" vertex $ \vd, v =>
         unsafeWithGPUShaderPtr "SDL_CreateGPUGraphicsPipeline" fragment $ \fd, f => do
           sameVertex <- primIO (prim__gpuPointerEqual d vd)
           sameFragment <- primIO (prim__gpuPointerEqual d fd)
           if sameVertex == 0 || sameFragment == 0
              then invalid "SDL_CreateGPUGraphicsPipeline" "Shaders belong to different GPU devices"
              else thenResult (checkColors device config.samples config.colors) $ \_ =>
                thenResult (checkDepth device config.samples config.depthStencil) $ \_ =>
                  withResource (map (map (\p => (d, p))) (acquirePipeline d v f config))
                    (\(owner, pipeline) => primIO (prim__releaseGPUGraphicsPipeline owner pipeline))
                    (\resource => action (MkGPUGraphicsPipeline resource config vs.layout fs.layout))

||| Returns the immutable state of a live graphics pipeline.
|||
export
getGPUGraphicsPipelineConfig : GPUGraphicsPipeline -> IO (Either SDLError GPUGraphicsPipelineConfig)
getGPUGraphicsPipelineConfig (MkGPUGraphicsPipeline resource config _ _) =
  useResource "GPU graphics pipeline configuration" resource (\_ => pure (Right config))

||| Unsafe synchronous bridge to an owned graphics pipeline and its device.
|||
export
unsafeWithGPUGraphicsPipelinePtr : String -> GPUGraphicsPipeline ->
                                   (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUGraphicsPipelinePtr op (MkGPUGraphicsPipeline resource _ _ _) action =
  useResource op resource (\(d, p) => action d p)

||| Returns the declared resource layouts of a live pipeline's two stages.
|||
export
getGPUGraphicsPipelineLayouts : GPUGraphicsPipeline -> IO (Either SDLError (GPUShaderLayout, GPUShaderLayout))
getGPUGraphicsPipelineLayouts (MkGPUGraphicsPipeline resource _ vertex fragment) =
  useResource "GPU graphics pipeline layouts" resource (\_ => pure (Right (vertex, fragment)))
