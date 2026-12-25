module SDL3.GPU.Resources

import Data.Bits
import Data.IORef
import Data.Maybe
import Data.Nat
import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Memory
import SDL3.Raw
import public SDL3.GPU

%default total

||| GPU buffer usage selectors supported by SDL 3.4.
|||
public export
data GPUBufferUsage = GPUVertexBuffer | GPUIndexBuffer | GPUIndirectBuffer
                    | GPUGraphicsBufferRead | GPUComputeBufferRead | GPUComputeBufferWrite

||| Direction of a CPU-visible transfer buffer.
|||
public export
data GPUTransferDirection = GPUUpload | GPUDownload

||| An owned device buffer with exactly n logical bytes.
|||
export
data GPUBuffer : Nat -> Type where
  MkGPUBuffer : Resource (AnyPtr, AnyPtr) -> List GPUBufferUsage -> GPUBuffer n

||| A nonempty byte range, represented without native integer narrowing.
|||
public export
record GPUByteRange where
  constructor MkGPUByteRange
  offset : Nat
  length : Nat

||| A CPU-visible transfer buffer, indexed by direction and byte capacity.
||| The slot tracks the most recent successfully populated byte range.
|||
export
data GPUTransferBuffer : GPUTransferDirection -> Nat -> Type where
  MkGPUTransferBuffer : Resource (AnyPtr, AnyPtr) -> IORef (Maybe GPUByteRange) -> GPUTransferBuffer direction n

||| Dimensions, mip levels, usages and format of an owned GPU texture.
||| Layer count means depth for a 3D texture and faces for cube textures.
|||
public export
record GPUTextureConfig where
  constructor MkGPUTextureConfig
  kind : GPUTextureType
  format : GPUTextureFormat
  usages : List GPUTextureUsage
  width : Nat
  height : Nat
  layers : Nat
  mipLevels : Nat
  samples : GPUSampleCount

||| An owned texture with immutable allocation metadata.
|||
export
data GPUTexture : Type where
  MkGPUTexture : Resource (AnyPtr, AnyPtr) -> GPUTextureConfig -> GPUTexture

||| A rectangular or volumetric region of one mip and array layer.
|||
public export
record GPUImageRegion where
  constructor MkGPUImageRegion
  mip : Nat
  layer : Nat
  x : Nat
  y : Nat
  z : Nat
  width : Nat
  height : Nat
  depth : Nat

||| The sampler's minification and magnification filter.
|||
public export
data GPUFilter = GPUNearest | GPULinear

||| Mipmap interpolation mode.
|||
public export
data GPUMipmapMode = GPUMipNearest | GPUMipLinear

||| Sampler addressing for coordinates outside the unit interval.
|||
public export
data GPUAddressMode = GPURepeat | GPUMirroredRepeat | GPUClampToEdge

||| Comparison operations shared by samplers and future pipelines.
|||
public export
data GPUCompareOp = GPUCompareNever | GPUCompareLess | GPUCompareEqual
                  | GPUCompareLessEqual | GPUCompareGreater | GPUCompareNotEqual
                  | GPUCompareGreaterEqual | GPUCompareAlways

||| Sampler filtering, address modes, LOD range and optional comparison.
|||
public export
record GPUSamplerConfig where
  constructor MkGPUSamplerConfig
  minFilter : GPUFilter
  magFilter : GPUFilter
  mipmapMode : GPUMipmapMode
  addressU : GPUAddressMode
  addressV : GPUAddressMode
  addressW : GPUAddressMode
  lodBias : Double
  minLOD : Double
  maxLOD : Double
  anisotropy : Maybe Double
  comparison : Maybe GPUCompareOp

||| Default linear clamp sampler with no anisotropy or comparison.
|||
public export
defaultGPUSamplerConfig : GPUSamplerConfig
defaultGPUSamplerConfig =
  MkGPUSamplerConfig GPULinear GPULinear GPUMipLinear GPUClampToEdge GPUClampToEdge GPUClampToEdge
    0 0 1000 Nothing Nothing

||| Owned sampler associated with one GPU device.
|||
export
data GPUSamplerHandle : Type where
  MkGPUSamplerHandle : Resource (AnyPtr, AnyPtr) -> GPUSamplerHandle

||| Checks SDL's positive Uint32 allocation limit.
|||
export
validGPUSize : Nat -> Bool
validGPUSize n = n > 0 && n <= 4294967295

||| Checks a nonempty range in arbitrary precision before narrowing.
|||
export
validGPUByteRange : Nat -> GPUByteRange -> Bool
validGPUByteRange capacity range =
  validGPUSize range.length && range.offset <= 4294967295 &&
  range.offset + range.length <= min capacity 4294967295

||| Tests alignment with arbitrary-precision integer remainder.
||| Nat remainder uses repeated subtraction, which is too slow for large buffers.
|||
alignedTo : Nat -> Nat -> Bool
alignedTo value alignment =
  alignment /= 0 && mod (the Integer (cast value)) (cast alignment) == 0

||| Divides a natural number by two using the integer primitive.
||| This avoids the linear-time Nat division used for large mip dimensions.
|||
halfNat : Nat -> Nat
halfNat n = cast (div (the Integer (cast n)) 2)

||| Rejects copy ranges that are not four-byte aligned.
|||
alignedRange : GPUByteRange -> Bool
alignedRange range = alignedTo range.offset 4 && alignedTo range.length 4

||| Checks whether the requested range is within initialized transfer bytes.
|||
containsRange : GPUByteRange -> GPUByteRange -> Bool
containsRange initialized requested =
  requested.offset >= initialized.offset &&
  requested.offset + requested.length <= initialized.offset + initialized.length

||| Produces a structured argument or resource-ownership failure.
|||
invalid : String -> String -> IO (Either SDLError a)
invalid op message = pure (Left (MkSDLError op message))

||| Brackets a device-owned native pointer inside a live GPU device.
|||
withOwned : String -> GPUDevice -> (AnyPtr -> PrimIO AnyPtr) ->
            (AnyPtr -> AnyPtr -> PrimIO ()) ->
            (Resource (AnyPtr, AnyPtr) -> IO (Either SDLError a)) -> IO (Either SDLError a)
withOwned op device acquire release action =
  unsafeWithGPUDevicePtr op device $ \d =>
    withResource (map (map (\p => (d, p))) (openNative op (acquire d)))
      (\(owner, ptr) => primIO (release owner ptr)) action

||| Checks both live resource slots and their device identity before using them.
|||
withPair : String -> Resource (AnyPtr, AnyPtr) -> Resource (AnyPtr, AnyPtr) ->
           (AnyPtr -> AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
withPair op first second action =
  useResource op first $ \(d, p) =>
    useResource op second $ \(e, q) => do
      same <- primIO (prim__gpuPointerEqual d e)
      if same == 0 then invalid op "GPU resources belong to different devices"
         else action d p q

||| Maps a buffer usage selector to the native shim table.
|||
bufferUsageTag : GPUBufferUsage -> Bits32
bufferUsageTag GPUVertexBuffer = 0
bufferUsageTag GPUIndexBuffer = 1
bufferUsageTag GPUIndirectBuffer = 2
bufferUsageTag GPUGraphicsBufferRead = 3
bufferUsageTag GPUComputeBufferRead = 4
bufferUsageTag GPUComputeBufferWrite = 5

||| Combines GPU buffer usage flags.
|||
export
gpuBufferUsageMask : List GPUBufferUsage -> IO Bits32
gpuBufferUsageMask [] = pure 0
gpuBufferUsageMask (usage :: rest) = do
  flag <- primIO (prim__gpuBufferUsage (bufferUsageTag usage))
  flags <- gpuBufferUsageMask rest
  pure (flag .|. flags)

||| Validates buffer size and exclusive vertex/index roles.
|||
export
validGPUBufferConfig : Nat -> List GPUBufferUsage -> Bool
validGPUBufferConfig size usages =
  validGPUSize size && not (null usages) &&
  not (any isVertex usages && any isIndex usages)
  where
    isVertex : GPUBufferUsage -> Bool
    isVertex GPUVertexBuffer = True
    isVertex _ = False

    isIndex : GPUBufferUsage -> Bool
    isIndex GPUIndexBuffer = True
    isIndex _ = False

||| Creates a length-indexed GPU buffer and releases it at scope exit.
|||
export
withGPUBuffer : GPUDevice -> (n : Nat) -> List GPUBufferUsage ->
                (GPUBuffer n -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUBuffer device n usages action =
  if not (validGPUBufferConfig n usages) then invalid "SDL_CreateGPUBuffer" "Invalid buffer size or usage"
     else do
       flags <- gpuBufferUsageMask usages
       withOwned "SDL_CreateGPUBuffer" device (\d => prim__createGPUBuffer d flags (cast n))
         prim__releaseGPUBuffer (\resource => action (MkGPUBuffer resource usages))

||| Unsafe synchronous bridge for a live GPU buffer and its owning device.
|||
export
unsafeWithGPUBufferPtr : String -> GPUBuffer n ->
                         (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUBufferPtr op (MkGPUBuffer resource _) action =
  useResource op resource (\(d, p) => action d p)

||| Returns the declared buffer usages while the buffer is live.
|||
export
getGPUBufferUsages : GPUBuffer n -> IO (Either SDLError (List GPUBufferUsage))
getGPUBufferUsages (MkGPUBuffer resource usages) =
  useResource "GPU buffer usages" resource (\_ => pure (Right usages))

||| Resolves the transfer direction to the native selector.
|||
transferTag : GPUTransferDirection -> Bits32
transferTag GPUUpload = 0
transferTag GPUDownload = 1

||| Allocates a direction-indexed transfer buffer with no initialized bytes.
|||
export
withGPUTransferBuffer : GPUDevice -> (direction : GPUTransferDirection) -> (n : Nat) ->
                        (GPUTransferBuffer direction n -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUTransferBuffer device direction n action =
  if not (validGPUSize n) then invalid "SDL_CreateGPUTransferBuffer" "Invalid transfer buffer size"
     else do
       usage <- primIO (prim__gpuTransferUsage (transferTag direction))
       withOwned "SDL_CreateGPUTransferBuffer" device (\d => prim__createGPUTransferBuffer d usage (cast n))
         prim__releaseGPUTransferBuffer (\resource => do
           state <- newIORef Nothing
           action (MkGPUTransferBuffer resource state))

||| Copies CPU bytes into an upload buffer and records the most recent range.
||| The C shim maps and unmaps synchronously without exposing mapped memory.
|||
export
writeGPUTransferBuffer : {n, m : Nat} -> GPUTransferBuffer GPUUpload n -> ByteBuffer m ->
                         (cpuOffset : Nat) -> GPUByteRange -> IO (Either SDLError ())
writeGPUTransferBuffer (MkGPUTransferBuffer resource state) bytes cpuOffset range =
  useResource "write GPU transfer buffer" resource $ \(d, p) =>
    unsafeWithBufferPtr "write GPU transfer buffer" bytes $ \b =>
      if not (validGPUByteRange n range && validGPUByteRange m (MkGPUByteRange cpuOffset range.length))
         then invalid "write GPU transfer buffer" "Transfer exceeds buffer capacity"
         else do
           writeIORef state Nothing
           result <- check "SDL_MapGPUTransferBuffer" (prim__writeGPUTransferBuffer d p b (cast range.offset) (cast cpuOffset) (cast range.length))
           case result of
             Left err => pure (Left err)
             Right () => do
               writeIORef state (Just range)
               pure (Right ())

||| Reads a range covered by the last completed download into scoped CPU bytes.
|||
export
readGPUTransferBuffer : {n, m : Nat} -> GPUTransferBuffer GPUDownload n -> ByteBuffer m ->
                        (cpuOffset : Nat) -> GPUByteRange -> IO (Either SDLError ())
readGPUTransferBuffer (MkGPUTransferBuffer resource state) bytes cpuOffset range =
  useResource "read GPU transfer buffer" resource $ \(d, p) =>
    unsafeWithBufferPtr "read GPU transfer buffer" bytes $ \b =>
      if not (validGPUByteRange n range && validGPUByteRange m (MkGPUByteRange cpuOffset range.length))
         then invalid "read GPU transfer buffer" "Transfer exceeds buffer capacity"
         else do
           available <- readIORef state
           if not (maybe False (\r => containsRange r range) available)
              then invalid "read GPU transfer buffer" "Range was not populated by the last successful download"
              else check "SDL_MapGPUTransferBuffer" (prim__readGPUTransferBuffer d p b (cast range.offset) (cast cpuOffset) (cast range.length))

||| Uploads an initialized transfer range to a same-device GPU buffer.
|||
export
uploadGPUBuffer : {n, m : Nat} -> GPUTransferBuffer GPUUpload n -> GPUBuffer m ->
                  GPUByteRange -> (destinationOffset : Nat) -> IO (Either SDLError ())
uploadGPUBuffer (MkGPUTransferBuffer transfer state) (MkGPUBuffer buffer _) range destinationOffset =
  withPair "SDL_UploadToGPUBuffer" transfer buffer $ \d, t, b =>
    let dst = MkGPUByteRange destinationOffset range.length in
    if not (validGPUByteRange n range && validGPUByteRange m dst && alignedRange range && alignedRange dst)
       then invalid "SDL_UploadToGPUBuffer" "Invalid or unaligned copy range"
       else do
         available <- readIORef state
         if not (maybe False (\r => containsRange r range) available)
            then invalid "SDL_UploadToGPUBuffer" "Upload range is uninitialized"
            else check "SDL_UploadToGPUBuffer" (prim__uploadGPUBuffer d t (cast range.offset) b (cast destinationOffset) (cast range.length))

||| Downloads a device range and records it only after its fence completes.
|||
export
downloadGPUBuffer : {n, m : Nat} -> GPUBuffer m -> GPUTransferBuffer GPUDownload n ->
                    GPUByteRange -> (destinationOffset : Nat) -> IO (Either SDLError ())
downloadGPUBuffer (MkGPUBuffer buffer _) (MkGPUTransferBuffer transfer state) range destinationOffset =
  withPair "SDL_DownloadFromGPUBuffer" buffer transfer $ \d, b, t =>
    let dst = MkGPUByteRange destinationOffset range.length in
    if not (validGPUByteRange m range && validGPUByteRange n dst && alignedRange range && alignedRange dst)
       then invalid "SDL_DownloadFromGPUBuffer" "Invalid or unaligned copy range"
       else do
         writeIORef state Nothing
         result <- check "SDL_DownloadFromGPUBuffer" (prim__downloadGPUBuffer d t (cast destinationOffset) b (cast range.offset) (cast range.length))
         case result of
           Left err => pure (Left err)
           Right () => do
             writeIORef state (Just dst)
             pure (Right ())

||| Copies between distinct live same-device buffers.
|||
export
copyGPUBuffer : {n, m : Nat} -> GPUBuffer n -> GPUBuffer m ->
                GPUByteRange -> (destinationOffset : Nat) -> IO (Either SDLError ())
copyGPUBuffer (MkGPUBuffer source _) (MkGPUBuffer destination _) range destinationOffset =
  withPair "SDL_CopyGPUBufferToBuffer" source destination $ \d, p, q => do
    same <- primIO (prim__gpuPointerEqual p q)
    let dst = MkGPUByteRange destinationOffset range.length
    if same /= 0 || not (validGPUByteRange n range && validGPUByteRange m dst && alignedRange range && alignedRange dst)
       then invalid "SDL_CopyGPUBufferToBuffer" "Buffers must be distinct with valid aligned ranges"
       else check "SDL_CopyGPUBufferToBuffer" (prim__copyGPUBuffer d p (cast range.offset) q (cast destinationOffset) (cast range.length))

||| Computes a mip dimension with a minimum of one texel.
|||
export
gpuMipDimension : Nat -> Nat -> Nat
gpuMipDimension size Z = max 1 size
gpuMipDimension size (S level) =
  if size <= 1 then 1 else gpuMipDimension (halfNat size) level

||| Counts legal mip levels using bounded fuel for Uint32 dimensions.
|||
mipCount : Nat -> Nat -> Nat
mipCount Z _ = 0
mipCount (S fuel) size =
  if size <= 1 then 1 else S (mipCount fuel (halfNat size))

||| Checks shape constraints for layered, cube and volume textures.
|||
validShape : GPUTextureConfig -> Bool
validShape config = case config.kind of
  GPUTexture2D => config.layers == 1
  GPUTexture2DArray => True
  GPUTexture3D => True
  GPUTextureCube => config.width == config.height && config.layers == 6
  GPUTextureCubeArray => config.width == config.height && alignedTo config.layers 6

||| True for single-sample textures.
|||
singleSample : GPUSampleCount -> Bool
singleSample GPUSamples1 = True
singleSample _ = False

||| Checks dimensions, cube faces, mip count and multisample shape.
|||
export
validGPUTextureConfig : GPUTextureConfig -> Bool
validGPUTextureConfig config =
  all validGPUSize [config.width, config.height, config.layers, config.mipLevels] &&
  validShape config && not (null config.usages) &&
  config.mipLevels <= mipCount 32 (max config.width (max config.height
    (case config.kind of GPUTexture3D => config.layers; _ => 1))) &&
  (singleSample config.samples ||
    (case config.kind of
      GPUTexture2D => config.mipLevels == 1 && any isTarget config.usages
      _ => False)) &&
  not (any isColor config.usages && any isDepth config.usages) &&
  not (any isSampler config.usages && any isStorageRead config.usages)
  where
    isColor : GPUTextureUsage -> Bool
    isColor GPUColorTarget = True
    isColor _ = False

    isDepth : GPUTextureUsage -> Bool
    isDepth GPUDepthStencilTarget = True
    isDepth _ = False

    isTarget : GPUTextureUsage -> Bool
    isTarget u = isColor u || isDepth u

    isSampler : GPUTextureUsage -> Bool
    isSampler GPUSampler = True
    isSampler _ = False

    isStorageRead : GPUTextureUsage -> Bool
    isStorageRead GPUGraphicsStorageRead = True
    isStorageRead _ = False

||| Creates a texture after checking the supplied shape and native capabilities.
|||
export
withGPUTexture : GPUDevice -> GPUTextureConfig -> (GPUTexture -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUTexture device config action =
  if not (validGPUTextureConfig config) then invalid "SDL_CreateGPUTexture" "Invalid texture configuration"
     else do
       supported <- gpuTextureSupportsFormat device config.format config.kind config.usages
       samples <- if singleSample config.samples then pure (Right True)
                  else gpuTextureSupportsSampleCount device config.format config.samples
       case (supported, samples) of
         (Left err, _) => pure (Left err)
         (_, Left err) => pure (Left err)
         (Right True, Right True) => do
           kind <- gpuTextureTypeCode config.kind
           count <- gpuSampleCountCode config.samples
           usage <- gpuTextureUsageMask config.usages
           withOwned "SDL_CreateGPUTexture" device
             (\d => prim__createGPUTexture d kind (gpuTextureFormatCode config.format) usage
               (cast config.width) (cast config.height) (cast config.layers) (cast config.mipLevels) count)
             prim__releaseGPUTexture (\resource => action (MkGPUTexture resource config))
         _ => invalid "SDL_CreateGPUTexture" "Texture format, usage or sample count is unsupported"

||| Returns a live texture's immutable allocation configuration.
|||
export
getGPUTextureConfig : GPUTexture -> IO (Either SDLError GPUTextureConfig)
getGPUTextureConfig (MkGPUTexture resource config) =
  useResource "GPU texture configuration" resource (\_ => pure (Right config))

||| Unsafe synchronous bridge for a live owned texture and its device.
|||
export
unsafeWithGPUTexturePtr : String -> GPUTexture ->
                          (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUTexturePtr op (MkGPUTexture resource _) action =
  useResource op resource (\(d, p) => action d p)

||| Returns an entire mip subresource extent and array layer.
|||
export
fullGPUImageRegion : GPUTextureConfig -> Nat -> Nat -> GPUImageRegion
fullGPUImageRegion config mip layer = MkGPUImageRegion mip layer 0 0 0
  (gpuMipDimension config.width mip) (gpuMipDimension config.height mip)
  (case config.kind of GPUTexture3D => gpuMipDimension config.layers mip; _ => 1)

||| Validates mip and layer selection with arbitrary-precision region arithmetic.
|||
export
validGPUImageRegion : GPUTextureConfig -> GPUImageRegion -> Bool
validGPUImageRegion config region =
  validGPUTextureConfig config && region.mip < config.mipLevels &&
  all validGPUSize [region.width, region.height, region.depth] &&
  region.x + region.width <= gpuMipDimension config.width region.mip &&
  region.y + region.height <= gpuMipDimension config.height region.mip &&
  (case config.kind of
    GPUTexture3D => region.layer == 0 && region.z + region.depth <= gpuMipDimension config.layers region.mip
    _ => region.layer < config.layers && region.z == 0 && region.depth == 1)

||| Returns tightly packed bytes for a checked single-sample uncompressed color region.
||| Compressed, depth/stencil and multisampled transfers are not supported here.
|||
export
gpuImageRegionBytes : GPUTextureConfig -> GPUImageRegion -> IO (Either SDLError Nat)
gpuImageRegionBytes config region =
  if not (validGPUImageRegion config region && singleSample config.samples)
     then invalid "GPU image region" "Invalid or multisampled texture region"
     else do
       texel <- primIO (prim__gpuColorTexelBytes (gpuTextureFormatCode config.format))
       let length = cast texel * region.width * region.height * region.depth
       if texel == 0 || not (validGPUSize length)
          then invalid "GPU image region" "Unsupported transfer format or byte count"
          else pure (Right length)

||| Checks tightly packed texture bytes and native texel offset alignment.
|||
imageTransferRange : GPUTextureConfig -> GPUImageRegion -> Nat -> Nat -> IO (Either SDLError GPUByteRange)
imageTransferRange config region capacity offset = do
  size <- gpuImageRegionBytes config region
  case size of
    Left err => pure (Left err)
    Right bytes => do
      texel <- primIO (prim__gpuColorTexelBytes (gpuTextureFormatCode config.format))
      let range = MkGPUByteRange offset bytes
      if validGPUByteRange capacity range && alignedTo offset (cast texel)
         then pure (Right range)
         else invalid "GPU image transfer" "Invalid transfer range or texel alignment"

||| Transfers tightly packed upload bytes to a checked texture region.
|||
export
uploadGPUTexture : {n : Nat} -> GPUTransferBuffer GPUUpload n -> GPUTexture ->
                   Nat -> GPUImageRegion -> IO (Either SDLError ())
uploadGPUTexture (MkGPUTransferBuffer transfer state) (MkGPUTexture texture config) offset region =
  withPair "SDL_UploadToGPUTexture" transfer texture $ \d, t, p => do
    result <- imageTransferRange config region n offset
    case result of
      Left err => pure (Left err)
      Right range => do
        available <- readIORef state
        if not (maybe False (\r => containsRange r range) available)
           then invalid "SDL_UploadToGPUTexture" "Upload range is uninitialized"
           else check "SDL_UploadToGPUTexture" (prim__uploadGPUTexture d t (cast offset) p
             (cast region.mip) (cast region.layer) (cast region.x) (cast region.y) (cast region.z)
             (cast region.width) (cast region.height) (cast region.depth))

||| Downloads a checked texture region into a tightly packed transfer buffer.
|||
export
downloadGPUTexture : {n : Nat} -> GPUTexture -> GPUTransferBuffer GPUDownload n ->
                     GPUImageRegion -> Nat -> IO (Either SDLError ())
downloadGPUTexture (MkGPUTexture texture config) (MkGPUTransferBuffer transfer state) region offset =
  withPair "SDL_DownloadFromGPUTexture" texture transfer $ \d, p, t => do
    result <- imageTransferRange config region n offset
    case result of
      Left err => pure (Left err)
      Right range => do
        writeIORef state Nothing
        copied <- check "SDL_DownloadFromGPUTexture" (prim__downloadGPUTexture d t (cast offset) p
          (cast region.mip) (cast region.layer) (cast region.x) (cast region.y) (cast region.z)
          (cast region.width) (cast region.height) (cast region.depth))
        case copied of
          Left err => pure (Left err)
          Right () => do
            writeIORef state (Just range)
            pure (Right ())

||| Copies complete matching color subresources between distinct textures.
|||
export
copyGPUTexture : GPUTexture -> GPUTexture -> (srcMip : Nat) -> (srcLayer : Nat) ->
                 (dstMip : Nat) -> (dstLayer : Nat) -> IO (Either SDLError ())
copyGPUTexture (MkGPUTexture source sc) (MkGPUTexture destination dc) sm sl dm dl =
  withPair "SDL_CopyGPUTextureToTexture" source destination $ \d, p, q => do
    same <- primIO (prim__gpuPointerEqual p q)
    sk <- gpuTextureTypeCode sc.kind
    dk <- gpuTextureTypeCode dc.kind
    let sr = fullGPUImageRegion sc sm sl
    let dr = fullGPUImageRegion dc dm dl
    a <- gpuImageRegionBytes sc sr
    b <- gpuImageRegionBytes dc dr
    case (a, b) of
      (Left err, _) => pure (Left err)
      (_, Left err) => pure (Left err)
      (Right _, Right _) =>
        if same /= 0 || sk /= dk || sc.format /= dc.format ||
           sr.width /= dr.width || sr.height /= dr.height || sr.depth /= dr.depth
           then invalid "SDL_CopyGPUTextureToTexture" "Texture subresources must be distinct, compatible and equally sized"
           else check "SDL_CopyGPUTextureToTexture" (prim__copyGPUTexture d p (cast sm) (cast sl) q (cast dm) (cast dl)
                  (cast sr.width) (cast sr.height) (cast sr.depth))

||| Maps a filter selector to a stable shim tag.
|||
filterTag : GPUFilter -> Bits32
filterTag GPUNearest = 0
filterTag GPULinear = 1

||| Maps a mipmap filter selector.
|||
mipmapTag : GPUMipmapMode -> Bits32
mipmapTag GPUMipNearest = 0
mipmapTag GPUMipLinear = 1

||| Maps a sampler address selector.
|||
addressTag : GPUAddressMode -> Bits32
addressTag GPURepeat = 0
addressTag GPUMirroredRepeat = 1
addressTag GPUClampToEdge = 2

||| Maps a sampler comparison selector.
|||
compareTag : GPUCompareOp -> Bits32
compareTag GPUCompareNever = 0
compareTag GPUCompareLess = 1
compareTag GPUCompareEqual = 2
compareTag GPUCompareLessEqual = 3
compareTag GPUCompareGreater = 4
compareTag GPUCompareNotEqual = 5
compareTag GPUCompareGreaterEqual = 6
compareTag GPUCompareAlways = 7

||| Resolves a comparison operation for samplers and graphics pipelines.
|||
export
gpuCompareOpCode : GPUCompareOp -> IO Bits32
gpuCompareOpCode op = primIO (prim__gpuCompareOp (compareTag op))

||| Creates a scoped GPU sampler using validated native floating-point options.
|||
export
withGPUSampler : GPUDevice -> GPUSamplerConfig -> (GPUSamplerHandle -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUSampler device config action = do
  minFilter <- primIO (prim__gpuFilter (filterTag config.minFilter))
  magFilter <- primIO (prim__gpuFilter (filterTag config.magFilter))
  mipmap <- primIO (prim__gpuMipmapMode (mipmapTag config.mipmapMode))
  u <- primIO (prim__gpuAddressMode (addressTag config.addressU))
  v <- primIO (prim__gpuAddressMode (addressTag config.addressV))
  w <- primIO (prim__gpuAddressMode (addressTag config.addressW))
  comparison <- gpuCompareOpCode (fromMaybe GPUCompareAlways config.comparison)
  let enableAniso : Bits32 = maybe 0 (const 1) config.anisotropy
  let enableCompare : Bits32 = maybe 0 (const 1) config.comparison
  withOwned "SDL_CreateGPUSampler" device
    (\d => prim__createGPUSampler d minFilter magFilter mipmap u v w config.lodBias
      (fromMaybe 1 config.anisotropy) enableAniso comparison enableCompare config.minLOD config.maxLOD)
    prim__releaseGPUSampler (action . MkGPUSamplerHandle)

||| Unsafe synchronous bridge for a live sampler and its owning device.
|||
export
unsafeWithGPUSamplerPtr : String -> GPUSamplerHandle ->
                          (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUSamplerPtr op (MkGPUSamplerHandle resource) action =
  useResource op resource (\(d, p) => action d p)
