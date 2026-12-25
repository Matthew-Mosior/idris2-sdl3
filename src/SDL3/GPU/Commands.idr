module SDL3.GPU.Commands

import Data.Bits
import Data.IORef
import Data.List
import Data.Maybe
import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Memory
import SDL3.Raw
import public SDL3.GPU.Pipeline

%default total

||| A scoped command buffer, with shared pass and swapchain acquisition state.
|||
export
data GPUCommandBuffer : Type where
  MkGPUCommandBuffer : Resource (AnyPtr, AnyPtr) -> IORef Bool -> IORef Bool -> GPUCommandBuffer

||| A scoped fence associated with a submitted command buffer.
|||
export
data GPUFence : Type where
  MkGPUFence : Resource (AnyPtr, AnyPtr) -> GPUFence

||| Whether to wait for a drawable or try to acquire it immediately.
|||
public export
data GPUFrameMode = GPUWaitForFrame | GPUTryFrame

||| Actual drawable dimensions and native format, not the requested window size.
|||
public export
record GPUFrameInfo where
  constructor MkGPUFrameInfo
  width : Nat
  height : Nat
  format : GPUTextureFormat

||| A borrowed write-only swapchain image, tied to its acquiring command.
|||
export
data GPUSwapchainImage : Type where
  MkGPUSwapchainImage : Resource (AnyPtr, AnyPtr, AnyPtr) -> GPUFrameInfo -> GPUSwapchainImage

||| Produces a structured managed validation failure.
|||
invalid : String -> String -> IO (Either SDLError a)
invalid op message = pure (Left (MkSDLError op message))

||| Sequences structured results without abandoning a resource scope.
|||
thenResult : IO (Either SDLError a) -> (a -> IO (Either SDLError b)) -> IO (Either SDLError b)
thenResult operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Preserves a primary error and reports a secondary cleanup error if present.
|||
combine : Either SDLError a -> Either SDLError () -> Either SDLError a
combine (Right value) (Right ()) = Right value
combine (Right _) (Left err) = Left err
combine (Left err) (Right ()) = Left err
combine (Left err) (Left cleanup) = Left (MkSDLError err.operation (err.message ++ " (cleanup: " ++ show cleanup ++ ")"))

||| Checks native pointer identity.
|||
samePtr : AnyPtr -> AnyPtr -> IO Bool
samePtr a b = (/= 0) <$> primIO (prim__gpuPointerEqual a b)

||| Checks signaled status without blocking.
|||
export
queryGPUFence : GPUFence -> IO (Either SDLError Bool)
queryGPUFence (MkGPUFence resource) =
  useResource "SDL_QueryGPUFence" resource $ \(d, f) =>
    Right . (/= 0) <$> primIO (prim__queryGPUFence d f)

||| Waits for a scoped completion fence.
|||
export
waitGPUFence : GPUFence -> IO (Either SDLError ())
waitGPUFence (MkGPUFence resource) =
  useResource "SDL_WaitForGPUFences" resource $ \(d, f) =>
    check "SDL_WaitForGPUFences" (prim__waitGPUFence d f)

||| Consumes a command buffer, exposes its fence and waits before releasing it.
||| A callback failure does not bypass the completion wait.
|||
submitWithFence : AnyPtr -> AnyPtr -> (GPUFence -> IO (Either SDLError a)) -> IO (Either SDLError a)
submitWithFence d cmd action =
  withResource (map (map (\f => (d, f)))
    (openNative "SDL_SubmitGPUCommandBufferAndAcquireFence" (prim__submitGPUCommandBufferFence cmd)))
    (\(device, f) => primIO (prim__releaseGPUFence device f)) $ \resource => do
      let fence = MkGPUFence resource
      result <- action fence
      completed <- waitGPUFence fence
      pure (combine result completed)

||| Records a command scope and consumes its native pointer exactly once.
||| SDL prohibits cancellation after acquiring a non-null swapchain image.
|||
runCommands : AnyPtr -> (GPUCommandBuffer -> IO (Either SDLError a)) ->
              (a -> Maybe b) -> (a -> GPUFence -> IO (Either SDLError b)) -> IO (Either SDLError b)
runCommands d recordCommands cancelResult afterSubmit =
  withResource (map (map (\cmd => (d, cmd)))
    (openNative "SDL_AcquireGPUCommandBuffer" (prim__acquireGPUCommandBuffer d)))
    (\_ => pure ()) $ \resource =>
      useResource "GPU command recording" resource $ \(_, cmd) => do
        active <- newIORef False
        acquired <- newIORef False
        result <- recordCommands (MkGPUCommandBuffer resource active acquired)
        closeResource resource (\_ => pure ())
        present <- readIORef acquired
        case result of
          Right value =>
            case (present, cancelResult value) of
              (False, Just skipped) => do
                cleanup <- check "SDL_CancelGPUCommandBuffer" (prim__cancelGPUCommandBuffer cmd)
                pure (combine (Right skipped) cleanup)
              _ => submitWithFence d cmd (afterSubmit value)
          Left err =>
            if present then do
              cleanup <- submitWithFence d cmd (\_ => pure (Right ()))
              pure (combine (Left err) cleanup)
            else do
              cleanup <- check "SDL_CancelGPUCommandBuffer" (prim__cancelGPUCommandBuffer cmd)
              pure (combine (Left err) cleanup)

||| Records, submits and waits, allowing fence observation after command recording.
||| The command handle is already closed before the fence callback begins.
|||
export
withGPUCommandBufferFence : GPUDevice -> (GPUCommandBuffer -> IO (Either SDLError a)) ->
                            (a -> GPUFence -> IO (Either SDLError b)) -> IO (Either SDLError b)
withGPUCommandBufferFence device recordCommands afterSubmit =
  unsafeWithGPURecording device $ \d => runCommands d recordCommands (const Nothing) afterSubmit

||| Records and synchronously submits commands, or cancels on a returned failure.
|||
export
withGPUCommandBuffer : GPUDevice -> (GPUCommandBuffer -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPUCommandBuffer device action =
  withGPUCommandBufferFence device action (\value, _ => pure (Right value))

||| Returns live acquired image metadata without exposing the native image.
|||
export
getGPUSwapchainImageInfo : GPUSwapchainImage -> IO (Either SDLError GPUFrameInfo)
getGPUSwapchainImageInfo (MkGPUSwapchainImage resource info) =
  useResource "GPU swapchain image" resource (\_ => pure (Right info))

||| Native wait versus nonblocking acquire selector.
|||
frameTag : GPUFrameMode -> Bits32
frameTag GPUWaitForFrame = 1
frameTag GPUTryFrame = 0

||| Acquires exactly one borrowed drawable inside a command scope.
||| A successful null drawable results in Right Nothing, not an SDL error.
|||
acquireFrame : GPUCommandBuffer -> AnyPtr -> GPUTextureFormat -> GPUFrameMode ->
               (GPUSwapchainImage -> IO (Either SDLError a)) -> IO (Either SDLError (Maybe a))
acquireFrame (MkGPUCommandBuffer resource _ acquired) window format mode action =
  useResource "GPU acquire frame" resource $ \(d, cmd) =>
    withResource (openNative "SDL_AcquireGPUSwapchainTexture" (prim__acquireGPUFrame cmd window (frameTag mode)))
      (primIO . prim__free) $ \snapshot =>
        useResource "GPU frame snapshot" snapshot $ \p => do
          texture <- primIO (prim__gpuFrameTexture p)
          absent <- primIO (prim__isNull texture)
          if absent /= 0 then pure (Right Nothing)
            else do
              writeIORef acquired True
              width <- primIO (prim__gpuFrameWidth p)
              height <- primIO (prim__gpuFrameHeight p)
              if width == 0 || height == 0 then invalid "GPU acquire frame" "Invalid drawable extent"
                else withResource (pure (Right (d, cmd, texture))) (\_ => pure ()) $ \image =>
                  map (map Just) (action (MkGPUSwapchainImage image (MkGPUFrameInfo (cast width) (cast height) format)))

||| Acquires a drawable, records a frame, submits it for presentation and waits.
||| On a returned error after acquisition SDL still requires submission.
||| No drawable is exposed when the window is minimized or not ready.
|||
export
withGPUFrame : GPUDevice -> GPUWindow -> GPUFrameMode ->
               (GPUCommandBuffer -> GPUSwapchainImage -> IO (Either SDLError a)) ->
               IO (Either SDLError (Maybe a))
withGPUFrame device window mode action =
  unsafeWithGPURecording device $ \d =>
    unsafeWithGPUFrameWindow window $ \owner, w => do
      same <- samePtr d owner
      if not same then invalid "GPU frame" "Window belongs to another device"
        else thenResult (getGPUSwapchainTextureFormat window) $ \format =>
          runCommands d (\cmd => acquireFrame cmd w format mode (action cmd))
            (\value => if isNothing value then Just Nothing else Nothing)
            (\value, _ => pure (Right value))

||| Attachment load action.
|||
public export
data GPULoadOp = GPULoad | GPUClear | GPUDontCare

||| Depth/stencil store action.
|||
public export
data GPUStoreOp = GPUStore | GPUDiscard

||| Color store action, optionally resolving an MSAA attachment.
|||
public export
data GPUColorStore = GPUStoreColor | GPUDiscardColor
                   | GPUResolveColor GPUTexture | GPUResolveAndStoreColor GPUTexture

||| Floating point color, including HDR clear values.
|||
public export
record GPUClearColor where
  constructor MkGPUClearColor
  red : Double
  green : Double
  blue : Double
  alpha : Double

||| A base-level owned color attachment with load/store operations.
|||
public export
record GPUColorAttachment where
  constructor MkGPUColorAttachment
  texture : GPUTexture
  clearColor : GPUClearColor
  loadOp : GPULoadOp
  storeOp : GPUColorStore

||| A base-level depth/stencil attachment with independent operations.
|||
public export
record GPUDepthAttachment where
  constructor MkGPUDepthAttachment
  texture : GPUTexture
  clearDepth : Double
  clearStencil : Bits8
  depthLoad : GPULoadOp
  depthStore : GPUStoreOp
  stencilLoad : GPULoadOp
  stencilStore : GPUStoreOp

||| Actual attachment properties checked against the bound pipeline.
|||
record AttachmentInfo where
  constructor MkAttachmentInfo
  format : GPUTextureFormat
  width : Nat
  height : Nat
  samples : GPUSampleCount

||| Render target signature including all attached native pointers.
|||
record PassTargets where
  constructor MkPassTargets
  colors : List AttachmentInfo
  depth : Maybe AttachmentInfo
  pointers : List AnyPtr

||| Vertex buffer binding footprint for draw validation.
|||
public export
record GPUVertexBindingRange where
  constructor MkGPUVertexBindingRange
  slot : Nat
  capacity : Nat
  offset : Nat

||| Index buffer size in bytes, with its base offset and element width.
|||
record IndexRange where
  constructor MkIndexRange
  capacity : Nat
  offset : Nat
  elementBytes : Nat

||| State tracking for one shader stage's declared resource bindings.
|||
record StageBindings where
  constructor MkStageBindings
  samplers : List Nat
  textures : List Nat
  buffers : List Nat
  uniforms : List Nat

||| Current pipeline and records of all managed bindings.
|||
record BoundPipeline where
  constructor MkBoundPipeline
  config : GPUGraphicsPipelineConfig
  pipeline : GPUGraphicsPipeline
  liveBindings : List (Bits32, Nat, IO (Either SDLError ()))
  vertexLayout : GPUShaderLayout
  fragmentLayout : GPUShaderLayout
  vertexBindings : List GPUVertexBindingRange
  indexBinding : Maybe IndexRange
  vertexResources : StageBindings
  fragmentResources : StageBindings

||| A render pass that is only live within its recording callback.
|||
export
data GPURenderPass : Type where
  MkGPURenderPass : Resource (AnyPtr, AnyPtr, AnyPtr) -> PassTargets ->
                    IORef (Maybe BoundPipeline) -> GPURenderPass

||| Converts a load selector into a native shim tag.
|||
loadTag : GPULoadOp -> Bits32
loadTag GPULoad = 0
loadTag GPUClear = 1
loadTag GPUDontCare = 2

||| Converts depth/stencil store selection into a native shim tag.
|||
storeTag : GPUStoreOp -> Bits32
storeTag GPUStore = 0
storeTag GPUDiscard = 1

||| Returns whether the sample counts match.
|||
sameSamples : GPUSampleCount -> GPUSampleCount -> Bool
sameSamples GPUSamples1 GPUSamples1 = True
sameSamples GPUSamples2 GPUSamples2 = True
sameSamples GPUSamples4 GPUSamples4 = True
sameSamples GPUSamples8 GPUSamples8 = True
sameSamples _ _ = False

||| Checks a texture usage without exposing native flag values.
|||
hasTextureUsage : GPUTextureUsage -> GPUTextureConfig -> IO Bool
hasTextureUsage usage config = do
  required <- gpuTextureUsageMask [usage]
  actual <- gpuTextureUsageMask config.usages
  pure ((actual .&. required) == required)

||| Checks a buffer usage from its retained declaration.
|||
hasBufferUsage : GPUBufferUsage -> List GPUBufferUsage -> IO Bool
hasBufferUsage usage usages = do
  required <- gpuBufferUsageMask [usage]
  actual <- gpuBufferUsageMask usages
  pure ((actual .&. required) == required)

||| Finds a native pointer among live attachments.
|||
hasPointer : AnyPtr -> List AnyPtr -> IO Bool
hasPointer _ [] = pure False
hasPointer p (q :: qs) = do
  equal <- samePtr p q
  if equal then pure True else hasPointer p qs

||| Borrows an owned 2D texture after checking usage, device and uniqueness.
|||
withAttachment : AnyPtr -> GPUTextureUsage -> List AnyPtr -> GPUTexture ->
                 (AnyPtr -> AttachmentInfo -> IO (Either SDLError a)) -> IO (Either SDLError a)
withAttachment d required used texture action =
  thenResult (getGPUTextureConfig texture) $ \config =>
    unsafeWithGPUTexturePtr "GPU attachment" texture $ \owner, ptr => do
      same <- samePtr d owner
      duplicate <- hasPointer ptr used
      usage <- hasTextureUsage required config
      case config.kind of
        GPUTexture2D =>
          if same && not duplicate && usage
            then action ptr (MkAttachmentInfo config.format config.width config.height config.samples)
            else invalid "GPU attachment" "Wrong device, duplicated texture or missing target usage"
        _ => invalid "GPU attachment" "Only base-level 2D attachments are supported"

||| Checks identical attachment extents and sample counts.
|||
sameExtent : AttachmentInfo -> AttachmentInfo -> Bool
sameExtent a b = a.width == b.width && a.height == b.height && sameSamples a.samples b.samples

||| Checks compatibility with previously declared attachments.
|||
extentMatches : AttachmentInfo -> List AttachmentInfo -> Bool
extentMatches a = all (sameExtent a)

||| Appends native color state, including a validated optional resolve target.
|||
addColor : AnyPtr -> AnyPtr -> List AnyPtr -> GPUColorAttachment -> AnyPtr -> AttachmentInfo ->
           IO (Either SDLError (List AnyPtr))
addColor d descriptor used color ptr info = do
  load <- primIO (prim__gpuLoadOp (loadTag color.loadOp))
  let clear = color.clearColor
  let append = \tag, resolve => do
        store <- primIO (prim__gpuStoreOp tag)
        check "GPU color attachment" (prim__gpuRenderAddColor descriptor ptr clear.red clear.green clear.blue clear.alpha load store resolve)
  case color.storeOp of
    GPUStoreColor => map (map (const (ptr :: used))) (append 0 ptr)
    GPUDiscardColor => map (map (const (ptr :: used))) (append 1 ptr)
    GPUResolveColor texture => resolveColor append texture 2
    GPUResolveAndStoreColor texture => resolveColor append texture 3
  where
    resolveColor : (Bits32 -> AnyPtr -> IO (Either SDLError ())) -> GPUTexture -> Bits32 ->
                   IO (Either SDLError (List AnyPtr))
    resolveColor append texture tag =
      withAttachment d GPUColorTarget (ptr :: used) texture $ \rp, ri =>
        if sameSamples info.samples GPUSamples1 || not (sameSamples ri.samples GPUSamples1) ||
           info.format /= ri.format || info.width /= ri.width || info.height /= ri.height
          then invalid "GPU color resolve" "Resolve requires matching single-sample destination and multisample source"
          else map (map (const (rp :: ptr :: used))) (append tag rp)

||| Marshals color targets in pipeline order and checks their common extent.
|||
marshalColors : AnyPtr -> AnyPtr -> List AnyPtr -> List AttachmentInfo -> List GPUColorAttachment ->
                IO (Either SDLError (List AnyPtr, List AttachmentInfo))
marshalColors _ _ used infos [] = pure (Right (used, reverse infos))
marshalColors d descriptor used infos (color :: rest) =
  withAttachment d GPUColorTarget used color.texture $ \ptr, info =>
    if not (extentMatches info infos) then invalid "GPU color attachment" "Attachment sizes or samples differ"
      else thenResult (addColor d descriptor used color ptr info) $ \next =>
        marshalColors d descriptor next (info :: infos) rest

||| Marshals the optional depth/stencil target and checks stencil capability.
|||
marshalDepth : AnyPtr -> AnyPtr -> List AnyPtr -> List AttachmentInfo -> Maybe GPUDepthAttachment ->
               IO (Either SDLError PassTargets)
marshalDepth _ _ used colors Nothing = pure (Right (MkPassTargets colors Nothing used))
marshalDepth d descriptor used colors (Just depth) =
  withAttachment d GPUDepthStencilTarget used depth.texture $ \ptr, info => do
    stencil <- primIO (prim__gpuStencilFormat (gpuTextureFormatCode info.format))
    let validStencil = stencil /= 0 || (loadTag depth.stencilLoad == 2 && storeTag depth.stencilStore == 1)
    if not (extentMatches info colors && validStencil)
      then invalid "GPU depth attachment" "Incompatible dimensions, samples or stencil operations"
      else do
        dl <- primIO (prim__gpuLoadOp (loadTag depth.depthLoad))
        ds <- primIO (prim__gpuStoreOp (storeTag depth.depthStore))
        sl <- primIO (prim__gpuLoadOp (loadTag depth.stencilLoad))
        ss <- primIO (prim__gpuStoreOp (storeTag depth.stencilStore))
        map (map (const (MkPassTargets colors (Just info) (ptr :: used))))
          (check "GPU depth attachment" (prim__gpuRenderSetDepth descriptor ptr depth.clearDepth depth.clearStencil dl ds sl ss))

||| Begins a render pass from a temporary descriptor, not retained after begin.
|||
acquirePass : AnyPtr -> (AnyPtr -> IO (Either SDLError PassTargets)) ->
              IO (Either SDLError (AnyPtr, PassTargets))
acquirePass cmd marshal =
  withResource (openNative "GPU render descriptor" prim__newGPURenderInfo) (primIO . prim__free) $ \resource =>
    useResource "GPU render descriptor" resource $ \descriptor =>
      thenResult (marshal descriptor) $ \targets =>
        map (map (\pass => (pass, targets)))
          (openNative "SDL_BeginGPURenderPass" (prim__beginGPURenderPass cmd descriptor))

||| Unsafe synchronous bridge that reserves the sole active command pass.
||| The callback must end any native pass before returning and must not submit.
|||
export
unsafeWithGPUCommandPass : String -> GPUCommandBuffer ->
                           (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithGPUCommandPass op (MkGPUCommandBuffer resource active _) action =
  useResource op resource $ \(d, cmd) => do
    busy <- readIORef active
    if busy then invalid op "A pass is already active"
      else do
        writeIORef active True
        result <- action d cmd
        writeIORef active False
        pure result

||| Enforces one live pass per command buffer and closes its aliases before ending.
|||
withPass : GPUCommandBuffer -> (AnyPtr -> AnyPtr -> AnyPtr -> IO (Either SDLError PassTargets)) ->
           (GPURenderPass -> IO (Either SDLError a)) -> IO (Either SDLError a)
withPass command marshal action =
  unsafeWithGPUCommandPass "SDL_BeginGPURenderPass" command $ \d, cmd =>
    thenResult (acquirePass cmd (marshal d cmd)) $ \(pass, targets) =>
      withResource (pure (Right (d, cmd, pass)))
        (\(_, _, p) => primIO (prim__endGPURenderPass p)) $ \slot => do
          bindings <- newIORef Nothing
          action (MkGPURenderPass slot targets bindings)

||| Records an offscreen render pass with up to four owned color attachments.
||| All attachments are base-level 2D textures, with an optional depth target.
|||
export
withGPURenderPass : GPUCommandBuffer -> List GPUColorAttachment -> Maybe GPUDepthAttachment ->
                    (GPURenderPass -> IO (Either SDLError a)) -> IO (Either SDLError a)
withGPURenderPass command colors depth action =
  if length colors > 4 || (null colors && isNothing depth)
    then invalid "SDL_BeginGPURenderPass" "Invalid attachment count"
    else withPass command (\d, _, descriptor =>
      thenResult (marshalColors d descriptor [] [] colors) $ \(used, infos) =>
        marshalDepth d descriptor used infos depth) action

||| Records a pass to a borrowed swapchain image with optional depth attachment.
||| Swapchain color is always stored for presentation.
|||
export
withGPUSwapchainPass : GPUCommandBuffer -> GPUSwapchainImage -> GPULoadOp -> GPUClearColor ->
                       Maybe GPUDepthAttachment -> (GPURenderPass -> IO (Either SDLError a)) ->
                       IO (Either SDLError a)
withGPUSwapchainPass command (MkGPUSwapchainImage resource info) load clear depth action =
  useResource "GPU swapchain render pass" resource $ \(owner, acquiredCmd, texture) =>
    withPass command (\d, cmd, descriptor => do
      same <- samePtr d owner
      matching <- samePtr cmd acquiredCmd
      if not (same && matching) then invalid "GPU swapchain render pass" "Drawable belongs to another command buffer"
        else do
          l <- primIO (prim__gpuLoadOp (loadTag load))
          s <- primIO (prim__gpuStoreOp 0)
          thenResult (check "GPU swapchain attachment" (prim__gpuRenderAddColor descriptor texture
            clear.red clear.green clear.blue clear.alpha l s texture)) $ \_ =>
              marshalDepth d descriptor [texture] [MkAttachmentInfo info.format info.width info.height GPUSamples1] depth) action

||| Checks the pipeline target formats and sample count against a pass.
|||
matchesTargets : GPUGraphicsPipelineConfig -> PassTargets -> Bool
matchesTargets config targets =
  map format config.colors == map format targets.colors &&
  map format config.depthStencil == map format targets.depth &&
  all (\a => sameSamples config.samples a.samples) targets.colors &&
  maybe True (\a => sameSamples config.samples a.samples) targets.depth

||| Empty resource binding state after a pipeline change.
|||
emptyBindings : StageBindings
emptyBindings = MkStageBindings [] [] [] []

||| Binds a live same-device pipeline compatible with all pass attachments.
||| A new bind resets managed binding state and requires resources to be rebound.
|||
export
bindGPUGraphicsPipeline : GPURenderPass -> GPUGraphicsPipeline -> IO (Either SDLError ())
bindGPUGraphicsPipeline (MkGPURenderPass resource targets bindings) pipeline =
  useResource "SDL_BindGPUGraphicsPipeline" resource $ \(d, _, pass) =>
    thenResult (getGPUGraphicsPipelineConfig pipeline) $ \config =>
      thenResult (getGPUGraphicsPipelineLayouts pipeline) $ \(vs, fs) =>
        unsafeWithGPUGraphicsPipelinePtr "SDL_BindGPUGraphicsPipeline" pipeline $ \owner, p => do
          same <- samePtr d owner
          if not (same && matchesTargets config targets)
            then invalid "SDL_BindGPUGraphicsPipeline" "Pipeline device or attachment signature does not match"
            else do
              primIO (prim__bindGPUGraphicsPipeline pass p)
              writeIORef bindings (Just (MkBoundPipeline config pipeline [] vs fs [] Nothing emptyBindings emptyBindings))
              pure (Right ())

||| Requires a live render pass and previously bound pipeline.
|||
withBound : String -> GPURenderPass ->
            (AnyPtr -> AnyPtr -> AnyPtr -> PassTargets -> IORef (Maybe BoundPipeline) -> BoundPipeline ->
              IO (Either SDLError a)) -> IO (Either SDLError a)
withBound op (MkGPURenderPass resource targets bindings) action =
  useResource op resource $ \(d, cmd, pass) => do
    current <- readIORef bindings
    case current of
      Nothing => invalid op "No graphics pipeline is bound"
      Just bound => action d cmd pass targets bindings bound

||| Replaces one liveness check when a resource binding changes.
|||
remember : Bits32 -> Nat -> IO (Either SDLError ()) -> BoundPipeline -> BoundPipeline
remember kind slot action bound =
  { liveBindings := (kind, slot, action) :: filter (\(k, s, _) => k /= kind || s /= slot) bound.liveBindings } bound

||| Checks all currently bound resource slots before drawing.
|||
checkLive : List (Bits32, Nat, IO (Either SDLError ())) -> IO (Either SDLError ())
checkLive [] = pure (Right ())
checkLive ((_, _, action) :: rest) = thenResult action (\_ => checkLive rest)

||| Checks the pipeline and its resource handles still belong to live scopes.
|||
checkDrawLive : BoundPipeline -> IO (Either SDLError ())
checkDrawLive bound =
  thenResult (getGPUGraphicsPipelineConfig bound.pipeline) (\_ => checkLive bound.liveBindings)

||| Binds one vertex buffer to a slot declared by the current pipeline.
|||
export
bindGPUVertexBuffer : {n : Nat} -> GPURenderPass -> Nat -> GPUBuffer n -> Nat -> IO (Either SDLError ())
bindGPUVertexBuffer pass slot buffer offset =
  withBound "SDL_BindGPUVertexBuffers" pass $ \d, _, p, _, ref, bound =>
    thenResult (getGPUBufferUsages buffer) $ \usages =>
      unsafeWithGPUBufferPtr "SDL_BindGPUVertexBuffers" buffer $ \owner, b => do
        same <- samePtr d owner
        usage <- hasBufferUsage GPUVertexBuffer usages
        if not (same && usage && offset < n && mod (the Integer (cast offset)) 4 == 0 &&
          any (\layout => layout.slot == slot && offset + layout.pitch <= n) bound.config.vertices.buffers)
          then invalid "SDL_BindGPUVertexBuffers" "Invalid vertex slot, buffer usage, device or offset"
          else do
            primIO (prim__bindGPUVertexBuffer p (cast slot) b (cast offset))
            let updated = MkGPUVertexBindingRange slot n offset :: filter (\v => v.slot /= slot) bound.vertexBindings
            writeIORef ref (Just (remember 0 slot (map (map (const ())) (getGPUBufferUsages buffer))
              ({ vertexBindings := updated } bound)))
            pure (Right ())

||| Index element width.
|||
public export
data GPUIndexSize = GPUIndex16 | GPUIndex32

||| Returns index element width in bytes.
|||
indexBytes : GPUIndexSize -> Nat
indexBytes GPUIndex16 = 2
indexBytes GPUIndex32 = 4

||| Native selector for an index element width.
|||
indexTag : GPUIndexSize -> Bits32
indexTag GPUIndex16 = 0
indexTag GPUIndex32 = 1

||| Binds a checked same-device index buffer.
|||
export
bindGPUIndexBuffer : {n : Nat} -> GPURenderPass -> GPUBuffer n -> Nat -> GPUIndexSize -> IO (Either SDLError ())
bindGPUIndexBuffer pass buffer offset size =
  withBound "SDL_BindGPUIndexBuffer" pass $ \d, _, p, _, ref, bound =>
    thenResult (getGPUBufferUsages buffer) $ \usages =>
      unsafeWithGPUBufferPtr "SDL_BindGPUIndexBuffer" buffer $ \owner, b => do
        same <- samePtr d owner
        usage <- hasBufferUsage GPUIndexBuffer usages
        let bytes = indexBytes size
        if not (same && usage && offset + bytes <= n &&
          mod (the Integer (cast offset)) (cast bytes) == 0)
          then invalid "SDL_BindGPUIndexBuffer" "Invalid index buffer usage, ownership or offset"
          else do
            native <- primIO (prim__gpuIndexElementSize (indexTag size))
            primIO (prim__bindGPUIndexBuffer p b (cast offset) native)
            writeIORef ref (Just (remember 1 0 (map (map (const ())) (getGPUBufferUsages buffer))
              ({ indexBinding := Just (MkIndexRange n offset bytes) } bound)))
            pure (Right ())

||| Stable vertex/fragment selector used by the binding shim.
|||
stageCode : GPUShaderStage -> Bits32
stageCode GPUVertexStage = 0
stageCode GPUFragmentStage = 1

||| Selects a stage's expected resource counts.
|||
layoutFor : GPUShaderStage -> BoundPipeline -> GPUShaderLayout
layoutFor GPUVertexStage bound = bound.vertexLayout
layoutFor GPUFragmentStage bound = bound.fragmentLayout

||| Updates resource binding state for one stage.
|||
updateStage : GPUShaderStage -> (StageBindings -> StageBindings) -> BoundPipeline -> BoundPipeline
updateStage GPUVertexStage f bound = { vertexResources := f bound.vertexResources } bound
updateStage GPUFragmentStage f bound = { fragmentResources := f bound.fragmentResources } bound

||| Adds a slot at most once to the tracked binding list.
|||
mark : Nat -> List Nat -> List Nat
mark n ns = if elem n ns then ns else n :: ns

||| Binds one sampled texture and sampler, rejecting active attachments.
|||
export
bindGPUTextureSampler : GPURenderPass -> GPUShaderStage -> Nat -> GPUTexture -> GPUSamplerHandle ->
                        IO (Either SDLError ())
bindGPUTextureSampler pass stage slot texture sampler =
  withBound "GPU texture sampler" pass $ \d, _, p, targets, ref, bound =>
    thenResult (getGPUTextureConfig texture) $ \config =>
      unsafeWithGPUTexturePtr "GPU texture sampler" texture $ \owner, t =>
        unsafeWithGPUSamplerPtr "GPU texture sampler" sampler $ \samplerOwner, s => do
          same <- samePtr d owner
          sameSampler <- samePtr d samplerOwner
          attached <- hasPointer t targets.pointers
          usage <- hasTextureUsage GPUSampler config
          if not (same && sameSampler && not attached && usage &&
                  sameSamples config.samples GPUSamples1 && slot < (layoutFor stage bound).samplers)
            then invalid "GPU texture sampler" "Invalid sampler slot, texture usage, samples or device"
            else do
              primIO (prim__bindGPUSampler p (stageCode stage) (cast slot) t s)
              let live = thenResult (getGPUTextureConfig texture) (\_ =>
                    unsafeWithGPUSamplerPtr "GPU sampler liveness" sampler (\_, _ => pure (Right ())))
              writeIORef ref (Just (remember (2 + stageCode stage) slot live
                (updateStage stage (\st => { samplers := mark slot st.samplers } st) bound)))
              pure (Right ())

||| Binds one read-only graphics storage texture, excluding active attachments.
|||
export
bindGPUGraphicsStorageTexture : GPURenderPass -> GPUShaderStage -> Nat -> GPUTexture -> IO (Either SDLError ())
bindGPUGraphicsStorageTexture pass stage slot texture =
  withBound "GPU graphics storage texture" pass $ \d, _, p, targets, ref, bound =>
    thenResult (getGPUTextureConfig texture) $ \config =>
      unsafeWithGPUTexturePtr "GPU graphics storage texture" texture $ \owner, t => do
        same <- samePtr d owner
        attached <- hasPointer t targets.pointers
        usage <- hasTextureUsage GPUGraphicsStorageRead config
        if not (same && not attached && usage && sameSamples config.samples GPUSamples1 &&
                slot < (layoutFor stage bound).storageTextures)
          then invalid "GPU graphics storage texture" "Invalid texture slot, usage, samples or device"
          else do
            primIO (prim__bindGPUStorageTexture p (stageCode stage) (cast slot) t)
            writeIORef ref (Just (remember (4 + stageCode stage) slot
              (map (map (const ())) (getGPUTextureConfig texture))
              (updateStage stage (\st => { textures := mark slot st.textures } st) bound)))
            pure (Right ())

||| Binds one read-only graphics storage buffer.
|||
export
bindGPUGraphicsStorageBuffer : GPURenderPass -> GPUShaderStage -> Nat -> GPUBuffer n -> IO (Either SDLError ())
bindGPUGraphicsStorageBuffer pass stage slot buffer =
  withBound "GPU graphics storage buffer" pass $ \d, _, p, _, ref, bound =>
    thenResult (getGPUBufferUsages buffer) $ \usages =>
      unsafeWithGPUBufferPtr "GPU graphics storage buffer" buffer $ \owner, b => do
        same <- samePtr d owner
        usage <- hasBufferUsage GPUGraphicsBufferRead usages
        if not (same && usage && slot < (layoutFor stage bound).storageBuffers)
          then invalid "GPU graphics storage buffer" "Invalid storage slot, usage or device"
          else do
            primIO (prim__bindGPUStorageBuffer p (stageCode stage) (cast slot) b)
            writeIORef ref (Just (remember (6 + stageCode stage) slot
              (map (map (const ())) (getGPUBufferUsages buffer))
              (updateStage stage (\st => { buffers := mark slot st.buffers } st) bound)))
            pure (Right ())

||| Pushes caller-packed uniform bytes. SDL copies the memory during this call.
||| The portable managed payload limit is 16 KiB with a four-byte alignment.
|||
export
pushGPUUniformData : {n : Nat} -> GPURenderPass -> GPUShaderStage -> Nat -> ByteBuffer n ->
                     GPUByteRange -> IO (Either SDLError ())
pushGPUUniformData pass stage slot bytes range =
  withBound "GPU uniform data" pass $ \_, cmd, _, _, ref, bound =>
    unsafeWithBufferPtr "GPU uniform data" bytes $ \ptr =>
      if not (validGPUByteRange n range && range.length <= 16384 &&
          mod (the Integer (cast range.length)) 4 == 0 &&
          mod (the Integer (cast range.offset)) 4 == 0 &&
          slot < (layoutFor stage bound).uniformBuffers)
        then invalid "GPU uniform data" "Invalid uniform slot, byte range or payload size"
        else do
          primIO (prim__pushGPUUniformData cmd (stageCode stage) (cast slot) ptr (cast range.offset) (cast range.length))
          writeIORef ref (Just (updateStage stage (\st => { uniforms := mark slot st.uniforms } st) bound))
          pure (Right ())

||| Validates a vertex binding footprint using arbitrary-precision arithmetic.
||| This conservatively requires the entire final stride inside the buffer.
|||
export
validGPUVertexDrawRange : GPUVertexBufferLayout -> GPUVertexBindingRange -> Nat -> Nat -> Bool
validGPUVertexDrawRange layout binding first count =
  validGPUSize count && first <= 4294967295 && first + count <= 4294967296 &&
  layout.slot == binding.slot && validGPUSize layout.pitch &&
  binding.offset + (first + count) * layout.pitch <= binding.capacity

||| Checks that all declared resource slots have been initialized.
|||
stageComplete : GPUShaderLayout -> StageBindings -> Bool
stageComplete layout bindings =
  length bindings.samplers == layout.samplers &&
  length bindings.textures == layout.storageTextures &&
  length bindings.buffers == layout.storageBuffers &&
  length bindings.uniforms == layout.uniformBuffers

||| Verifies vertex and instance buffer ranges for the draw.
|||
vertexComplete : BoundPipeline -> Nat -> Nat -> Nat -> Nat -> Bool
vertexComplete bound firstVertex vertices firstInstance instances =
  all validBinding bound.config.vertices.buffers
  where
    validBinding : GPUVertexBufferLayout -> Bool
    validBinding layout =
      any (\binding => case layout.rate of
        GPUPerVertex => validGPUVertexDrawRange layout binding firstVertex vertices
        GPUPerInstance => validGPUVertexDrawRange layout binding firstInstance instances)
        bound.vertexBindings

||| Checks positive native draw counts and representable first element indices.
|||
validDraw : Nat -> Nat -> Nat -> Nat -> Bool
validDraw elements instances firstElement firstInstance =
  validGPUSize elements && validGPUSize instances &&
  firstElement + elements <= 4294967296 && firstInstance + instances <= 4294967296

||| Draws nonindexed primitives after validating bound resources and byte ranges.
|||
export
drawGPUPrimitives : GPURenderPass -> Nat -> Nat -> Nat -> Nat -> IO (Either SDLError ())
drawGPUPrimitives pass vertices instances firstVertex firstInstance =
  withBound "SDL_DrawGPUPrimitives" pass $ \_, _, p, _, _, bound =>
    if not (validDraw vertices instances firstVertex firstInstance &&
            vertexComplete bound firstVertex vertices firstInstance instances &&
            stageComplete bound.vertexLayout bound.vertexResources &&
            stageComplete bound.fragmentLayout bound.fragmentResources)
      then invalid "SDL_DrawGPUPrimitives" "Invalid draw range or incomplete shader/vertex bindings"
      else thenResult (checkDrawLive bound) $ \_ => do
        primIO (prim__drawGPUPrimitives p (cast vertices) (cast instances) (cast firstVertex) (cast firstInstance))
        pure (Right ())

||| Draws indexed primitives with checked index and instance buffer footprints.
||| The caller must ensure GPU index values plus vertexOffset address valid vertices.
|||
export
drawGPUIndexedPrimitives : GPURenderPass -> Nat -> Nat -> Nat -> Int64 -> Nat -> IO (Either SDLError ())
drawGPUIndexedPrimitives pass indices instances firstIndex vertexOffset firstInstance =
  withBound "SDL_DrawGPUIndexedPrimitives" pass $ \_, _, p, _, _, bound =>
    let indexOK = maybe False (\i => i.offset + (firstIndex + indices) * i.elementBytes <= i.capacity) bound.indexBinding in
    if not (validDraw indices instances firstIndex firstInstance && indexOK &&
            vertexOffset >= -2147483648 && vertexOffset <= 2147483647 &&
            vertexComplete bound 0 1 firstInstance instances &&
            stageComplete bound.vertexLayout bound.vertexResources &&
            stageComplete bound.fragmentLayout bound.fragmentResources)
      then invalid "SDL_DrawGPUIndexedPrimitives" "Invalid index range or incomplete shader/vertex bindings"
      else thenResult (checkDrawLive bound) $ \_ => do
        primIO (prim__drawGPUIndexedPrimitives p (cast indices) (cast instances) (cast firstIndex) vertexOffset (cast firstInstance))
        pure (Right ())

||| A floating-point viewport including the depth interval.
|||
public export
record GPUViewport where
  constructor MkGPUViewport
  x : Double
  y : Double
  width : Double
  height : Double
  minDepth : Double
  maxDepth : Double

||| Sets the viewport of a live pass.
|||
export
setGPUViewport : GPURenderPass -> GPUViewport -> IO (Either SDLError ())
setGPUViewport (MkGPURenderPass resource targets _) v =
  useResource "SDL_SetGPUViewport" resource $ \(_, _, pass) =>
    let extent = case targets.colors of
          a :: _ => Just a
          [] => targets.depth
    in if maybe False (\a => v.x >= 0 && v.y >= 0 &&
                         v.x + v.width <= cast a.width && v.y + v.height <= cast a.height) extent
         then check "SDL_SetGPUViewport" (prim__setGPUViewport pass v.x v.y v.width v.height v.minDepth v.maxDepth)
         else invalid "SDL_SetGPUViewport" "Viewport exceeds attachment bounds"

||| A nonnegative scissor rectangle in target pixels.
|||
public export
record GPUScissor where
  constructor MkGPUScissor
  x : Nat
  y : Nat
  width : Nat
  height : Nat

||| Sets the scissor rectangle within the render target extent.
|||
export
setGPUScissor : GPURenderPass -> GPUScissor -> IO (Either SDLError ())
setGPUScissor (MkGPURenderPass resource targets _) rect =
  useResource "SDL_SetGPUScissor" resource $ \(_, _, pass) =>
    let extent = case targets.colors of
          a :: _ => Just a
          [] => targets.depth
    in if maybe False (\a => rect.x + rect.width <= min 2147483647 a.width &&
                        rect.y + rect.height <= min 2147483647 a.height) extent
         then check "SDL_SetGPUScissor" (prim__setGPUScissor pass (cast rect.x) (cast rect.y) (cast rect.width) (cast rect.height))
         else invalid "SDL_SetGPUScissor" "Scissor exceeds attachment bounds"

||| Sets nonnegative blend constants in the unit interval.
|||
export
setGPUBlendConstants : GPURenderPass -> GPUClearColor -> IO (Either SDLError ())
setGPUBlendConstants (MkGPURenderPass resource _ _) c =
  useResource "SDL_SetGPUBlendConstants" resource $ \(_, _, pass) =>
    check "SDL_SetGPUBlendConstants" (prim__setGPUBlendConstants pass c.red c.green c.blue c.alpha)

||| Sets the dynamic stencil reference.
|||
export
setGPUStencilReference : GPURenderPass -> Bits8 -> IO (Either SDLError ())
setGPUStencilReference (MkGPURenderPass resource _ _) ref =
  useResource "SDL_SetGPUStencilReference" resource $ \(_, _, pass) => do
    primIO (prim__setGPUStencilReference pass ref)
    pure (Right ())
