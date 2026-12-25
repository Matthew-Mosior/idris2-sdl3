module SDL3.GPU.Compute

import Data.Bits
import Data.IORef
import Data.List
import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Memory
import SDL3.Raw
import public SDL3.GPU.Commands

%default total

||| Resource counts in the compute shader's SDL binding order.
|||
public export
record GPUComputeLayout where
  constructor MkGPUComputeLayout
  samplers : Nat
  readTextures : Nat
  readBuffers : Nat
  writeTextures : Nat
  writeBuffers : Nat
  uniformBuffers : Nat

||| Dimensions of a workgroup or dispatch grid.
|||
public export
record GPUComputeSize where
  constructor MkGPUComputeSize
  x : Nat
  y : Nat
  z : Nat

||| Shader format, entry point, resource layout and declared local group size.
|||
public export
record GPUComputePipelineConfig where
  constructor MkGPUComputePipelineConfig
  format : GPUShaderFormat
  entryPoint : String
  layout : GPUComputeLayout
  threads : GPUComputeSize

||| Scoped device-owned compute pipeline.
|||
export
data GPUComputePipeline : Type where
  MkGPUComputePipeline : Resource (AnyPtr, AnyPtr) -> GPUComputePipelineConfig -> GPUComputePipeline

||| Conservative local workgroup limits, also checked by the native backend.
|||
export
validGPUComputeThreads : GPUComputeSize -> Bool
validGPUComputeThreads t =
  all validGPUSize [t.x, t.y, t.z] &&
  t.x <= 1024 && t.y <= 1024 && t.z <= 64 && t.x * t.y * t.z <= 1024

||| Validates code, metadata and local group dimensions before narrowing.
|||
export
validGPUComputePipelineConfig : Nat -> GPUComputePipelineConfig -> Bool
validGPUComputePipelineConfig bytes config =
  validGPUShaderConfig bytes (MkGPUShaderConfig config.format config.entryPoint
    (MkGPUShaderLayout config.layout.samplers config.layout.readTextures
      config.layout.readBuffers config.layout.uniformBuffers)) &&
  config.layout.writeTextures <= 8 && config.layout.writeBuffers <= 8 &&
  validGPUComputeThreads config.threads

||| Tests positive direct group counts within the native integer representation.
|||
export
validGPUComputeDispatch : GPUComputeSize -> Bool
validGPUComputeDispatch g = all validGPUSize [g.x, g.y, g.z]

||| Validates aligned space for the three native Uint32 indirect group counts.
|||
export
validGPUComputeIndirect : Nat -> Nat -> Bool
validGPUComputeIndirect capacity offset =
  validGPUByteRange capacity (MkGPUByteRange offset 12) &&
  mod (the Integer (cast offset)) 4 == 0

||| Returns a managed validation failure.
|||
invalid : String -> String -> IO (Either SDLError a)
invalid op message = pure (Left (MkSDLError op message))

||| Sequences fallible operations.
|||
thenResult : IO (Either SDLError a) -> (a -> IO (Either SDLError b)) -> IO (Either SDLError b)
thenResult operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Creates a compute pipeline borrowing native code only during creation.
|||
export
withGPUComputePipeline : {n : Nat} -> GPUDevice -> GPUComputePipelineConfig -> ByteBuffer n ->
                         (GPUComputePipeline -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUComputePipeline device config code action =
  if not (validGPUComputePipelineConfig n config)
    then invalid "SDL_CreateGPUComputePipeline" "Invalid compute shader metadata or code size"
    else unsafeWithGPUDevicePtr "SDL_CreateGPUComputePipeline" device $ \d =>
      thenResult (getGPUDeviceShaderFormats device) $ \formats => do
        supported <- hasGPUShaderFormat formats config.format
        if not supported then invalid "SDL_CreateGPUComputePipeline" "Shader format unsupported"
          else do
            MkGPUShaderFormats nativeFormat <- gpuShaderFormatMask [config.format]
            let l = config.layout
            let t = config.threads
            let acquire = unsafeWithBufferPtr "compute shader code" code $ \p =>
                  openNative "SDL_CreateGPUComputePipeline" (prim__createGPUComputePipeline d p (cast n)
                    config.entryPoint nativeFormat (cast l.samplers) (cast l.readTextures) (cast l.readBuffers)
                    (cast l.writeTextures) (cast l.writeBuffers) (cast l.uniformBuffers)
                    (cast t.x) (cast t.y) (cast t.z))
            withResource (map (map (\p => (d, p))) acquire)
              (\(owner, p) => primIO (prim__releaseGPUComputePipeline owner p))
              (\resource => action (MkGPUComputePipeline resource config))

||| Writes finite shader bytecode into a native temporary.
|||
writeCode : AnyPtr -> Bits64 -> List Bits8 -> IO ()
writeCode _ _ [] = pure ()
writeCode ptr offset (byte :: rest) = do
  primIO (prim__writeByte ptr offset byte)
  writeCode ptr (offset + 1) rest

||| Creates a compute pipeline from a list of shader bytes.
|||
export
withGPUComputePipelineBytes : GPUDevice -> GPUComputePipelineConfig -> List Bits8 ->
                              (GPUComputePipeline -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUComputePipelineBytes device config code action =
  if not (validGPUComputePipelineConfig (length code) config)
    then invalid "SDL_CreateGPUComputePipeline" "Invalid compute shader metadata or bytes"
    else withBytes (length code) $ \bytes =>
      thenResult (unsafeWithBufferPtr "compute code" bytes $ \p => do
        writeCode p 0 code
        pure (Right ())) $ \_ => withGPUComputePipeline device config bytes action

||| Creates a pipeline from non-NUL ASCII Metal shader source.
|||
export
withGPUMSLComputePipeline : GPUDevice -> String -> GPUComputeLayout -> GPUComputeSize -> String ->
                            (GPUComputePipeline -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUMSLComputePipeline device entry layout threads source action =
  let chars = unpack source in
  if any (\c => ord c == 0 || ord c > 127) chars
    then invalid "SDL_CreateGPUComputePipeline" "Expected non-NUL ASCII MSL source"
    else withGPUComputePipelineBytes device (MkGPUComputePipelineConfig GPUMSL entry layout threads)
      (map (cast . ord) chars) action

||| Returns immutable metadata of a live pipeline.
|||
export
getGPUComputePipelineConfig : GPUComputePipeline -> IO (Either SDLError GPUComputePipelineConfig)
getGPUComputePipelineConfig (MkGPUComputePipeline resource config) =
  useResource "GPU compute pipeline" resource (\_ => pure (Right config))

||| A writable single-sample 2D or 2D array texture subresource.
||| Cycling may discard prior contents of the texture.
|||
public export
record GPUComputeTextureBinding where
  constructor MkGPUComputeTextureBinding
  texture : GPUTexture
  mip : Nat
  layer : Nat
  cycle : Bool

||| A writable buffer of any capacity, with explicit cycling selection.
|||
public export
data GPUComputeBufferBinding : Type where
  MkGPUComputeBufferBinding : GPUBuffer n -> Bool -> GPUComputeBufferBinding

||| A native writable binding with a retained liveness check.
|||
record ComputeTarget where
  constructor MkComputeTarget
  pointer : AnyPtr
  live : IO (Either SDLError ())

||| State for the currently bound pipeline and initialized resource slots.
|||
record ComputeBindings where
  constructor MkComputeBindings
  pipeline : GPUComputePipeline
  layout : GPUComputeLayout
  slots : List (Bits32, Nat, IO (Either SDLError ()))

||| A compute pass borrowing its command and writable resources.
|||
export
data GPUComputePass : Type where
  MkGPUComputePass : Resource (AnyPtr, AnyPtr, AnyPtr) -> List ComputeTarget ->
                    List ComputeTarget -> IORef (Maybe ComputeBindings) -> GPUComputePass

||| Tests native pointer identity.
|||
samePtr : AnyPtr -> AnyPtr -> IO Bool
samePtr a b = (/= 0) <$> primIO (prim__gpuPointerEqual a b)

||| Rejects duplicate or aliased writable resources.
|||
contains : AnyPtr -> List ComputeTarget -> IO Bool
contains _ [] = pure False
contains p (t :: ts) = do
  same <- samePtr p t.pointer
  if same then pure True else contains p ts

||| Checks an individual texture usage bit.
|||
textureUsage : GPUTextureUsage -> GPUTextureConfig -> IO Bool
textureUsage usage config = do
  required <- gpuTextureUsageMask [usage]
  actual <- gpuTextureUsageMask config.usages
  pure ((actual .&. required) == required)

||| Checks an individual buffer usage bit.
|||
bufferUsage : GPUBufferUsage -> List GPUBufferUsage -> IO Bool
bufferUsage usage usages = do
  required <- gpuBufferUsageMask [usage]
  actual <- gpuBufferUsageMask usages
  pure ((actual .&. required) == required)

||| Converts a cycling selector to the shim ABI.
|||
flag : Bool -> Bits32
flag True = 1
flag False = 0

||| Checks texture shape and writable subresource indices.
|||
export
validGPUComputeTextureBinding : GPUTextureConfig -> Nat -> Nat -> Bool
validGPUComputeTextureBinding config mip layer =
  mip < config.mipLevels && layer < config.layers &&
  (case config.samples of GPUSamples1 => True; _ => False) &&
  (case config.kind of GPUTexture2D => layer == 0; GPUTexture2DArray => True; _ => False)

||| Marshals writable textures in slot order, rejecting aliases.
|||
marshalTextures : AnyPtr -> AnyPtr -> List ComputeTarget -> List GPUComputeTextureBinding ->
                  IO (Either SDLError (List ComputeTarget))
marshalTextures _ _ targets [] = pure (Right targets)
marshalTextures d descriptor targets (binding :: rest) =
  thenResult (getGPUTextureConfig binding.texture) $ \config =>
    unsafeWithGPUTexturePtr "compute writable texture" binding.texture $ \owner, p => do
      same <- samePtr d owner
      duplicate <- contains p targets
      write <- textureUsage GPUComputeStorageWrite config
      readWrite <- textureUsage GPUComputeStorageReadWrite config
      if not (same && not duplicate && (write || readWrite) &&
              validGPUComputeTextureBinding config binding.mip binding.layer)
        then invalid "GPU compute texture" "Invalid writable texture, subresource, device or alias"
        else thenResult (check "GPU compute texture" (prim__gpuComputeAddTexture descriptor p
          (cast binding.mip) (cast binding.layer) (flag binding.cycle))) $ \_ =>
            marshalTextures d descriptor (MkComputeTarget p
              (map (map (const ())) (getGPUTextureConfig binding.texture)) :: targets) rest

||| Marshals writable buffer bindings in slot order.
|||
marshalBuffers : AnyPtr -> AnyPtr -> List ComputeTarget -> List GPUComputeBufferBinding ->
                 IO (Either SDLError (List ComputeTarget))
marshalBuffers _ _ targets [] = pure (Right targets)
marshalBuffers d descriptor targets (MkGPUComputeBufferBinding buffer cycle :: rest) =
  thenResult (getGPUBufferUsages buffer) $ \usages =>
    unsafeWithGPUBufferPtr "compute writable buffer" buffer $ \owner, p => do
      same <- samePtr d owner
      duplicate <- contains p targets
      write <- bufferUsage GPUComputeBufferWrite usages
      if not (same && not duplicate && write)
        then invalid "GPU compute buffer" "Invalid writable buffer, device or alias"
        else thenResult (check "GPU compute buffer" (prim__gpuComputeAddBuffer descriptor p (flag cycle))) $ \_ =>
          marshalBuffers d descriptor (MkComputeTarget p
            (map (map (const ())) (getGPUBufferUsages buffer)) :: targets) rest

||| Begins a native pass using a temporary descriptor.
|||
acquireComputePass : AnyPtr -> AnyPtr -> List GPUComputeTextureBinding -> List GPUComputeBufferBinding ->
                     IO (Either SDLError (AnyPtr, List ComputeTarget, List ComputeTarget))
acquireComputePass d cmd textures buffers =
  withResource (openNative "GPU compute descriptor" prim__newGPUComputeInfo) (primIO . prim__free) $ \resource =>
    useResource "GPU compute descriptor" resource $ \descriptor =>
      thenResult (marshalTextures d descriptor [] textures) $ \ts =>
        thenResult (marshalBuffers d descriptor [] buffers) $ \bs =>
          map (map (\p => (p, ts, bs)))
            (openNative "SDL_BeginGPUComputePass" (prim__beginGPUComputePass cmd descriptor))

||| Records a scoped compute pass with fixed writable bindings in slot order.
||| Separate dependent dispatches into separate passes for synchronization.
|||
export
withGPUComputePass : GPUCommandBuffer -> List GPUComputeTextureBinding -> List GPUComputeBufferBinding ->
                     (GPUComputePass -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUComputePass command textures buffers action =
  if length textures > 8 || length buffers > 8
    then invalid "SDL_BeginGPUComputePass" "Too many writable resources"
    else unsafeWithGPUCommandPass "SDL_BeginGPUComputePass" command $ \d, cmd =>
      thenResult (acquireComputePass d cmd textures buffers) $ \(p, ts, bs) =>
        withResource (pure (Right (d, cmd, p)))
          (\(_, _, pass) => primIO (prim__endGPUComputePass pass)) $ \resource => do
            state <- newIORef Nothing
            action (MkGPUComputePass resource ts bs state)

||| Binds a live same-device pipeline with exact writable slot counts.
||| Rebinding resets managed read-only and uniform slot tracking.
|||
export
bindGPUComputePipeline : GPUComputePass -> GPUComputePipeline -> IO (Either SDLError ())
bindGPUComputePipeline (MkGPUComputePass resource ts bs state) pipeline@(MkGPUComputePipeline owned config) =
  useResource "SDL_BindGPUComputePipeline" resource $ \(d, _, pass) =>
    useResource "SDL_BindGPUComputePipeline" owned $ \(owner, p) => do
      same <- samePtr d owner
      if not (same && length ts == config.layout.writeTextures && length bs == config.layout.writeBuffers)
        then invalid "SDL_BindGPUComputePipeline" "Wrong device or writable binding count"
        else do
          primIO (prim__bindGPUComputePipeline pass p)
          writeIORef state (Just (MkComputeBindings pipeline config.layout []))
          pure (Right ())

||| Accesses the currently bound live pass and managed pipeline state.
|||
withBound : String -> GPUComputePass ->
            (AnyPtr -> AnyPtr -> AnyPtr -> List ComputeTarget -> List ComputeTarget ->
             IORef (Maybe ComputeBindings) -> ComputeBindings -> IO (Either SDLError a)) -> IO (Either SDLError a)
withBound op (MkGPUComputePass resource ts bs ref) action =
  useResource op resource $ \(d, cmd, pass) => do
    current <- readIORef ref
    case current of
      Nothing => invalid op "No compute pipeline bound"
      Just bound => thenResult (getGPUComputePipelineConfig bound.pipeline) $ \_ =>
        action d cmd pass ts bs ref bound

||| Records or replaces a slot's liveness check.
|||
remember : IORef (Maybe ComputeBindings) -> ComputeBindings -> Bits32 -> Nat ->
           IO (Either SDLError ()) -> IO (Either SDLError ())
remember ref bound kind slot live = do
  writeIORef ref (Just ({ slots := (kind, slot, live) ::
    filter (\(k, s, _) => k /= kind || s /= slot) bound.slots } bound))
  pure (Right ())

||| Binds a sampled texture and sampler, excluding writable texture aliases.
|||
export
bindGPUComputeSampler : GPUComputePass -> Nat -> GPUTexture -> GPUSamplerHandle -> IO (Either SDLError ())
bindGPUComputeSampler pass slot texture sampler =
  withBound "GPU compute sampler" pass $ \d, _, p, ts, _, ref, bound =>
    thenResult (getGPUTextureConfig texture) $ \config =>
      unsafeWithGPUTexturePtr "GPU compute sampler" texture $ \owner, t =>
        unsafeWithGPUSamplerPtr "GPU compute sampler" sampler $ \samplerOwner, s => do
          same <- samePtr d owner
          sameSampler <- samePtr d samplerOwner
          aliasing <- contains t ts
          usage <- textureUsage GPUSampler config
          if not (same && sameSampler && not aliasing && usage && slot < bound.layout.samplers &&
                  (case config.samples of GPUSamples1 => True; _ => False))
            then invalid "GPU compute sampler" "Invalid sampler slot, usage, samples, device or alias"
            else do
              primIO (prim__bindGPUComputeSampler p (cast slot) t s)
              remember ref bound 0 slot (thenResult (getGPUTextureConfig texture) (\_ =>
                unsafeWithGPUSamplerPtr "compute sampler liveness" sampler (\_, _ => pure (Right ()))))

||| Binds a read-only storage texture, excluding writable aliases.
|||
export
bindGPUComputeStorageTexture : GPUComputePass -> Nat -> GPUTexture -> IO (Either SDLError ())
bindGPUComputeStorageTexture pass slot texture =
  withBound "GPU compute read texture" pass $ \d, _, p, ts, _, ref, bound =>
    thenResult (getGPUTextureConfig texture) $ \config =>
      unsafeWithGPUTexturePtr "GPU compute read texture" texture $ \owner, t => do
        same <- samePtr d owner
        aliasing <- contains t ts
        usage <- textureUsage GPUComputeStorageRead config
        if not (same && not aliasing && usage && slot < bound.layout.readTextures &&
                (case config.samples of GPUSamples1 => True; _ => False))
          then invalid "GPU compute read texture" "Invalid texture slot, usage, samples, device or alias"
          else do
            primIO (prim__bindGPUComputeStorageTexture p (cast slot) t)
            remember ref bound 1 slot (map (map (const ())) (getGPUTextureConfig texture))

||| Binds a read-only storage buffer, excluding writable aliases.
|||
export
bindGPUComputeStorageBuffer : GPUComputePass -> Nat -> GPUBuffer n -> IO (Either SDLError ())
bindGPUComputeStorageBuffer pass slot buffer =
  withBound "GPU compute read buffer" pass $ \d, _, p, _, bs, ref, bound =>
    thenResult (getGPUBufferUsages buffer) $ \usages =>
      unsafeWithGPUBufferPtr "GPU compute read buffer" buffer $ \owner, b => do
        same <- samePtr d owner
        aliasing <- contains b bs
        usage <- bufferUsage GPUComputeBufferRead usages
        if not (same && not aliasing && usage && slot < bound.layout.readBuffers)
          then invalid "GPU compute read buffer" "Invalid buffer slot, usage, device or alias"
          else do
            primIO (prim__bindGPUComputeStorageBuffer p (cast slot) b)
            remember ref bound 2 slot (map (map (const ())) (getGPUBufferUsages buffer))

||| Pushes caller-packed uniform data, copied during this call.
|||
export
pushGPUComputeUniformData : {n : Nat} -> GPUComputePass -> Nat -> ByteBuffer n -> GPUByteRange ->
                            IO (Either SDLError ())
pushGPUComputeUniformData pass slot bytes range =
  withBound "GPU compute uniform" pass $ \_, cmd, _, _, _, ref, bound =>
    unsafeWithBufferPtr "GPU compute uniform" bytes $ \p =>
      if not (validGPUByteRange n range && range.length <= 16384 &&
          mod (the Integer (cast range.offset)) 4 == 0 &&
          mod (the Integer (cast range.length)) 4 == 0 && slot < bound.layout.uniformBuffers)
        then invalid "GPU compute uniform" "Invalid uniform slot, alignment or range"
        else do
          primIO (prim__pushGPUComputeUniformData cmd (cast slot) p (cast range.offset) (cast range.length))
          remember ref bound 3 slot (pure (Right ()))

||| Verifies every tracked read-only and uniform slot has been initialized.
|||
complete : ComputeBindings -> Bool
complete bound =
  length (filter (\(k, _, _) => k == 0) bound.slots) == bound.layout.samplers &&
  length (filter (\(k, _, _) => k == 1) bound.slots) == bound.layout.readTextures &&
  length (filter (\(k, _, _) => k == 2) bound.slots) == bound.layout.readBuffers &&
  length (filter (\(k, _, _) => k == 3) bound.slots) == bound.layout.uniformBuffers

||| Checks liveness of each bound resource.
|||
checkLive : List (IO (Either SDLError ())) -> IO (Either SDLError ())
checkLive [] = pure (Right ())
checkLive (action :: rest) = thenResult action (\_ => checkLive rest)

||| Requires a complete live binding set before recording work.
|||
ready : List ComputeTarget -> List ComputeTarget -> ComputeBindings -> IO (Either SDLError ())
ready ts bs bound =
  if not (complete bound) then invalid "GPU compute dispatch" "Missing resource bindings"
    else checkLive (map live ts ++ map live bs ++ map (\(_, _, l) => l) bound.slots)

||| Records direct workgroup dispatch.
||| The caller must ensure shader indexing fits resources and device limits.
|||
export
dispatchGPUCompute : GPUComputePass -> GPUComputeSize -> IO (Either SDLError ())
dispatchGPUCompute pass groups =
  withBound "SDL_DispatchGPUCompute" pass $ \_, _, p, ts, bs, _, bound =>
    if not (validGPUComputeDispatch groups) then invalid "SDL_DispatchGPUCompute" "Invalid group counts"
      else thenResult (ready ts bs bound) $ \_ => do
        primIO (prim__dispatchGPUCompute p (cast groups.x) (cast groups.y) (cast groups.z))
        pure (Right ())

||| Records dispatch from three packed Uint32 group counts in an indirect buffer.
||| Contents and actual workgroup limits remain the caller's responsibility.
|||
export
dispatchGPUComputeIndirect : {n : Nat} -> GPUComputePass -> GPUBuffer n -> Nat -> IO (Either SDLError ())
dispatchGPUComputeIndirect pass buffer offset =
  withBound "SDL_DispatchGPUComputeIndirect" pass $ \d, _, p, ts, bs, _, bound =>
    thenResult (getGPUBufferUsages buffer) $ \usages =>
      unsafeWithGPUBufferPtr "GPU indirect dispatch" buffer $ \owner, b => do
        same <- samePtr d owner
        aliasing <- contains b bs
        usage <- bufferUsage GPUIndirectBuffer usages
        if not (same && not aliasing && usage && validGPUComputeIndirect n offset)
          then invalid "SDL_DispatchGPUComputeIndirect" "Invalid indirect buffer, alias, offset or device"
          else thenResult (ready ts bs bound) $ \_ => do
            primIO (prim__dispatchGPUComputeIndirect p b (cast offset))
            pure (Right ())
