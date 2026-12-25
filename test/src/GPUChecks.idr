module GPUChecks

import SDL3
import Data.Fin
import System

%default covering

||| Extracts a successful result or fails the GPU checks.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Requires a structured GPU error.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected GPU failure"

||| Checks a GPU assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: GPU " ++ label)

||| Exercises native enum selectors and configuration validation without a GPU.
|||
selectorChecks : IO (List String)
selectorChecks = do
  drivers <- ok !getGPUDrivers
  formats <- gpuShaderFormatMask [GPUSPIRV, GPUMSL, GPUSPIRV]
  combined <- gpuShaderFormatMask [GPUMSL, GPUSPIRV]
  assert "deduplicated shader mask" (formats == combined)
  assert "SPIR-V flag" !(hasGPUShaderFormat formats GPUSPIRV)
  assert "MSL flag" !(hasGPUShaderFormat formats GPUMSL)
  assert "DXIL absent" (not !(hasGPUShaderFormat formats GPUDXIL))
  rgba <- gpuTextureFormat GPU_R8G8B8A8_UNORM
  bgra <- gpuTextureFormat GPU_B8G8R8A8_UNORM
  bc1 <- gpuTextureFormat GPU_BC1_RGBA_UNORM
  astc <- gpuTextureFormat GPU_ASTC_4x4_UNORM
  assert "different color formats" (rgba /= bgra)
  assert "RGBA texel size" (!(ok !(gpuTextureTexelBlockSize rgba)) == 4)
  assert "BC1 block size" (!(ok !(gpuTextureTexelBlockSize bc1)) == 8)
  assert "ASTC block size" (!(ok !(gpuTextureTexelBlockSize astc)) == 16)
  pixel <- pixelFormatFromGPUTextureFormat rgba
  case pixel of
    Nothing => die "Expected RGBA8 CPU pixel format"
    Just cpu => assert "pixel format round trip" (!(gpuTextureFormatFromPixelFormat cpu) == Just rgba)
  flags <- gpuTextureUsageMask [GPUSampler, GPUColorTarget, GPUSampler]
  assert "deduplicated texture usage mask" (flags == !(gpuTextureUsageMask [GPUColorTarget, GPUSampler]))
  bad !(gpuSupportsShaderFormats GPUAutomatic [])
  bad !(gpuSupportsShaderFormats (GPUNamed "") [GPUMSL])
  assert "zero and oversized GPU allocations" (not (validGPUSize 0) && not (validGPUSize 4294967296))
  assert "range checks" (validGPUByteRange 16 (MkGPUByteRange 4 12) &&
    not (validGPUByteRange 16 (MkGPUByteRange 4 13)))
  assert "incompatible vertex and index usages" (not (validGPUBufferConfig 16 [GPUVertexBuffer, GPUIndexBuffer]))
  mask <- gpuBufferUsageMask [GPUVertexBuffer, GPUVertexBuffer]
  assert "deduplicated buffer usage" (mask == !(gpuBufferUsageMask [GPUVertexBuffer]))
  let texture = MkGPUTextureConfig GPUTexture2D rgba [GPUSampler] 4 4 1 3 GPUSamples1
  assert "texture configuration" (validGPUTextureConfig texture)
  assert "mip extent" (gpuMipDimension 4 2 == 1)
  assert "texture bytes" (!(ok !(gpuImageRegionBytes texture (fullGPUImageRegion texture 0 0))) == 64)
  bad !(gpuImageRegionBytes texture (fullGPUImageRegion texture 3 0))
  let compressed = { format := bc1 } texture
  bad !(gpuImageRegionBytes compressed (fullGPUImageRegion compressed 0 0))
  -- Exercise the full Uint32 domain without allocating GPU memory.
  assert "large mip half" (gpuMipDimension 4294967295 1 == 2147483647)
  assert "large mip tail" (gpuMipDimension 4294967295 31 == 1)
  assert "mip arbitrary precision" (gpuMipDimension 18446744073709551616 1 == 9223372036854775808)
  let huge = { width := 4294967295, height := 4294967295 } texture
  assert "large mip count" (validGPUTextureConfig ({ mipLevels := 32 } huge) &&
    not (validGPUTextureConfig ({ mipLevels := 33 } huge)))
  let cube = MkGPUTextureConfig GPUTextureCubeArray rgba [GPUSampler] 4 4 4294967292 1 GPUSamples1
  assert "large cube alignment" (validGPUTextureConfig cube &&
    not (validGPUTextureConfig ({ layers := 4294967295 } cube)))
  bad !(gpuImageRegionBytes huge (fullGPUImageRegion huge 0 0))
  pure drivers

||| Checks pipeline descriptors without creating a GPU device.
|||
pipelineSelectors : IO ()
pipelineSelectors = do
  rgba <- gpuTextureFormat GPU_R8G8B8A8_UNORM
  let config = MkGPUShaderConfig GPUSPIRV "main" emptyGPUShaderLayout
  assert "shader code validation" (validGPUShaderConfig 4 config &&
    not (validGPUShaderConfig 0 config) && not (validGPUShaderConfig 3 config))
  assert "shader entrypoint validation" (not (validGPUShaderConfig 4 ({ entryPoint := "" } config)))
  assert "shader resource counts" (not (validGPUShaderConfig 4 ({ layout := MkGPUShaderLayout 0 0 0 5 } config)))
  let buffer = MkGPUVertexBufferLayout 0 12 GPUPerVertex
  let attribute = MkGPUVertexAttribute 0 0 GPUFloat3 0
  let layout = MkGPUVertexLayout [buffer] [attribute]
  assert "vertex format sizes" (gpuVertexElementBytes GPUFloat3 == 12 &&
    gpuVertexElementBytes GPUByte2Norm == 2 && gpuVertexElementBytes GPUHalf4 == 8)
  assert "valid vertex layout" (validGPUVertexLayout layout)
  assert "duplicate vertex buffers" (not (validGPUVertexLayout (MkGPUVertexLayout [buffer, buffer] [attribute])))
  assert "duplicate attribute location" (not (validGPUVertexLayout (MkGPUVertexLayout [buffer] [attribute, attribute])))
  assert "missing vertex binding" (not (validGPUVertexLayout (MkGPUVertexLayout [] [attribute])))
  assert "attribute exceeds pitch" (not (validGPUVertexLayout ({ attributes := [{ offset := 1 } attribute] } layout)))
  assert "attribute footprint overflow" (not (validGPUVertexLayout (MkGPUVertexLayout
    [MkGPUVertexBufferLayout 0 4294967295 GPUPerVertex] [MkGPUVertexAttribute 0 0 GPUFloat4 4294967292])))
  let pipeline = defaultGPUGraphicsPipelineConfig rgba
  assert "valid pipeline" (validGPUGraphicsPipelineConfig pipeline)
  assert "missing pipeline attachments" (not (validGPUGraphicsPipelineConfig ({ colors := [] } pipeline)))
  assert "alpha coverage requires multisampling" (not (validGPUGraphicsPipelineConfig ({ alphaToCoverage := True } pipeline)))
  mask <- gpuColorWriteMask [GPUWriteRed, GPUWriteAlpha, GPUWriteRed]
  assert "color mask deduplication" (mask == !(gpuColorWriteMask [GPUWriteRed, GPUWriteAlpha]) &&
    mask /= 0 && !(gpuColorWriteMask []) == 0)

||| Original minimal Metal vertex shader with one vertex attribute.
|||
vertexSource : String
vertexSource = "#include <metal_stdlib>\nusing namespace metal;\nstruct VertexInput { float2 position [[attribute(0)]]; };\nvertex float4 vertexMain(VertexInput input [[stage_in]]) { return float4(input.position, 0.0, 1.0); }\n"

||| Original minimal Metal fragment shader with an RGBA output.
|||
fragmentSource : String
fragmentSource = "#include <metal_stdlib>\nusing namespace metal;\nfragment float4 fragmentMain() { return float4(0.25, 0.5, 0.75, 1.0); }\n"

||| Tests large vertex-footprint arithmetic before native allocation.
|||
commandSelectors : IO ()
commandSelectors = do
  let layout = MkGPUVertexBufferLayout 0 16 GPUPerVertex
  let binding = MkGPUVertexBindingRange 0 4294967295 0
  assert "large draw range" (validGPUVertexDrawRange layout binding 0 268435455)
  assert "overflow draw range" (not (validGPUVertexDrawRange layout binding 0 268435456))
  assert "zero draw range" (not (validGPUVertexDrawRange layout binding 0 0))

||| Exercises shader-independent offscreen clears, command cancellation and fences.
|||
commandChecks : GPUDevice -> GPUTextureFormat -> IO (Either SDLError ())
commandChecks device rgba = do
  let config = MkGPUTextureConfig GPUTexture2D rgba [GPUColorTarget] 2 2 1 1 GPUSamples1
  withGPUTexture device config $ \texture => do
    let color = MkGPUColorAttachment texture (MkGPUClearColor 1 0 1 1) GPUClear GPUStoreColor
    escaped <- ok !(withGPUCommandBufferFence device (\cmd => do
      bad !(withGPUCommandBuffer {a = ()} device (\_ => pure (Right ())))
      bad !(withGPURenderPass {a = ()} cmd [color, color] Nothing (\_ => pure (Right ())))
      pass <- ok !(withGPURenderPass cmd [color] Nothing $ \pass => do
        bad !(withGPURenderPass {a = ()} cmd [color] Nothing (\_ => pure (Right ())))
        bad !(withGPUComputePass {a = ()} cmd [] [] (\_ => pure (Right ())))
        bad !(drawGPUPrimitives pass 3 1 0 0)
        bad !(setGPUViewport pass (MkGPUViewport 0 0 3 2 0 1))
        ok !(setGPUViewport pass (MkGPUViewport 0 0 2 2 0 1))
        ok !(setGPUScissor pass (MkGPUScissor 0 0 2 2))
        bad !(setGPUScissor pass (MkGPUScissor 1 0 2 2))
        pure (Right pass))
      bad !(setGPUScissor pass (MkGPUScissor 0 0 1 1))
      pure (Right cmd))
      (\cmd, fence => do
        bad !(withGPURenderPass {a = ()} cmd [color] Nothing (\_ => pure (Right ())))
        _ <- ok !(queryGPUFence fence)
        ok !(waitGPUFence fence)
        assert "signaled fence" !(ok !(queryGPUFence fence))
        pure (Right fence)))
    bad !(queryGPUFence escaped)
    cancelled <- withGPUCommandBuffer {a = ()} device $ \cmd =>
      withGPURenderPass cmd [MkGPUColorAttachment texture (MkGPUClearColor 0 1 0 1) GPUClear GPUStoreColor] Nothing $ \_ =>
        pure (Left (MkSDLError "test" "cancel recorded clear"))
    case cancelled of
      Left err => assert "original cancel error" (err.operation == "test")
      Right () => die "Expected command cancellation"
    ok !(withGPUTransferBuffer device GPUDownload 16 $ \down =>
      withBytes 16 $ \bytes => do
        ok !(downloadGPUTexture texture down (fullGPUImageRegion config 0 0) 0)
        ok !(readGPUTransferBuffer down bytes 0 (MkGPUByteRange 0 16))
        assert "clear readback and cancelled clear" (!(ok !(readByte bytes FZ)) == 255 &&
          !(ok !(readByte bytes (FS FZ))) == 0 && !(ok !(readByte bytes (FS (FS FZ)))) == 255 &&
          !(ok !(readByte bytes (FS (FS (FS FZ))))) == 255)
        pure (Right ()))
    supported <- ok !(gpuTextureSupportsSampleCount device rgba GPUSamples4)
    if supported
      then do
        ok !(withGPUTexture device ({ samples := GPUSamples4 } config) $ \msaa =>
          withGPUCommandBuffer device $ \cmd =>
            withGPURenderPass cmd [MkGPUColorAttachment msaa (MkGPUClearColor 0 0 1 1)
              GPUClear (GPUResolveColor texture)] Nothing (\_ => pure (Right ())))
        ok !(withGPUTransferBuffer device GPUDownload 16 $ \down =>
          withBytes 16 $ \bytes => do
            ok !(downloadGPUTexture texture down (fullGPUImageRegion config 0 0) 0)
            ok !(readGPUTransferBuffer down bytes 0 (MkGPUByteRange 0 16))
            assert "MSAA resolve readback" (!(ok !(readByte bytes FZ)) == 0 &&
              !(ok !(readByte bytes (FS FZ))) == 0 && !(ok !(readByte bytes (FS (FS FZ)))) == 255)
            pure (Right ()))
      else pure ()
    depthFormat <- gpuTextureFormat GPU_D32_FLOAT
    depthSupported <- ok !(gpuTextureSupportsFormat device depthFormat GPUTexture2D [GPUDepthStencilTarget])
    if depthSupported
      then ok !(withGPUTexture device (MkGPUTextureConfig GPUTexture2D depthFormat [GPUDepthStencilTarget]
        2 2 1 1 GPUSamples1) $ \depth =>
          withGPUCommandBuffer device $ \cmd =>
            withGPURenderPass cmd [] (Just (MkGPUDepthAttachment depth 1 0 GPUClear GPUStore GPUDontCare GPUDiscard))
              (\_ => pure (Right ())))
      else pure ()
    pure (Right ())

||| Fullscreen triangle using vertex IDs only, for deterministic pixel readback.
|||
triangleSource : String
triangleSource = "#include <metal_stdlib>\nusing namespace metal;\nvertex float4 drawTriangle(uint id [[vertex_id]]) { float2 p[3] = {float2(-1,-1), float2(3,-1), float2(-1,3)}; return float4(p[id],0,1); }"

||| Constant green output, distinguishable from the clear color.
|||
greenSource : String
greenSource = "#include <metal_stdlib>\nusing namespace metal;\nfragment float4 drawGreen(texture2d<float> tex [[texture(0)]], sampler smp [[sampler(0)]], constant float4& tint [[buffer(0)]]) { return tex.sample(smp, float2(0.5,0.5)) + tint; }"

||| Uploads a single green texel, binds texture/sampler and uniform data,
||| then draws and verifies one pixel from an offscreen indexed triangle.
|||
drawTarget : GPUDevice -> GPUTextureFormat -> GPUGraphicsPipeline -> GPUBuffer 8 -> IO (Either SDLError ())
drawTarget device rgba pipeline indices =
  let sampleConfig = MkGPUTextureConfig GPUTexture2D rgba [GPUSampler] 1 1 1 1 GPUSamples1
      targetConfig = MkGPUTextureConfig GPUTexture2D rgba [GPUColorTarget] 4 4 1 1 GPUSamples1
  in withGPUTexture device sampleConfig $ \sample =>
    withGPUSampler device defaultGPUSamplerConfig $ \sampler =>
      withGPUTransferBuffer device GPUUpload 4 $ \up =>
        withBytes 4 $ \texel => do
          ok !(writeByte texel (FS FZ) 255)
          ok !(writeByte texel (FS (FS (FS FZ))) 255)
          ok !(writeGPUTransferBuffer up texel 0 (MkGPUByteRange 0 4))
          ok !(uploadGPUTexture up sample 0 (fullGPUImageRegion sampleConfig 0 0))
          withBytes 16 $ \uniform =>
            withGPUTexture device targetConfig $ \texture => do
              let color = MkGPUColorAttachment texture (MkGPUClearColor 1 0 0 1) GPUClear GPUStoreColor
              ok !(withGPUCommandBuffer device $ \cmd =>
                withGPURenderPass cmd [color] Nothing $ \pass => do
                  ok !(bindGPUGraphicsPipeline pass pipeline)
                  bad !(drawGPUPrimitives pass 3 1 0 0)
                  bad !(bindGPUTextureSampler pass GPUFragmentStage 1 sample sampler)
                  bad !(bindGPUTextureSampler pass GPUFragmentStage 0 texture sampler)
                  ok !(bindGPUTextureSampler pass GPUFragmentStage 0 sample sampler)
                  bad !(pushGPUUniformData pass GPUFragmentStage 1 uniform (MkGPUByteRange 0 16))
                  ok !(pushGPUUniformData pass GPUFragmentStage 0 uniform (MkGPUByteRange 0 16))
                  bad !(drawGPUIndexedPrimitives pass 3 1 0 0 0)
                  ok !(bindGPUIndexBuffer pass indices 0 GPUIndex16)
                  bad !(drawGPUIndexedPrimitives pass 5 1 0 0 0)
                  ok !(drawGPUIndexedPrimitives pass 3 1 0 0 0)
                  pure (Right ()))
              withGPUTransferBuffer device GPUDownload 64 $ \down =>
                withBytes 64 $ \bytes => do
                  ok !(downloadGPUTexture texture down (fullGPUImageRegion targetConfig 0 0) 0)
                  ok !(readGPUTransferBuffer down bytes 0 (MkGPUByteRange 0 64))
                  assert "sampled triangle pixel" (!(ok !(readByte bytes FZ)) == 0 &&
                    !(ok !(readByte bytes (FS FZ))) == 255 && !(ok !(readByte bytes (FS (FS FZ)))) == 0)
                  pure (Right ())

||| Exercises a real indexed triangle and verifies the rendered image.
|||
drawChecks : GPUDevice -> GPUTextureFormat -> IO (Either SDLError ())
drawChecks device rgba = do
  formats <- ok !(getGPUDeviceShaderFormats device)
  msl <- hasGPUShaderFormat formats GPUMSL
  case msl of
    False => do
      putStrLn "SKIP: GPU draw fixture requires MSL support"
      pure (Right ())
    True =>
      withGPUMSLShader device GPUVertexStage "drawTriangle" emptyGPUShaderLayout triangleSource $ \vs =>
        withGPUMSLShader device GPUFragmentStage "drawGreen" (MkGPUShaderLayout 1 0 0 1) greenSource $ \fs =>
          withGPUGraphicsPipeline device vs fs (defaultGPUGraphicsPipelineConfig rgba) $ \pipeline =>
            withGPUBuffer device 8 [GPUIndexBuffer] $ \indices =>
              withGPUTransferBuffer device GPUUpload 8 $ \up =>
                withBytes 8 $ \indexData => do
                  -- 0, 1, 2 as native little-endian Uint16 on Metal.
                  ok !(writeByte indexData (FS (FS FZ)) 1)
                  ok !(writeByte indexData (FS (FS (FS (FS FZ)))) 2)
                  ok !(writeGPUTransferBuffer up indexData 0 (MkGPUByteRange 0 8))
                  ok !(uploadGPUBuffer up indices (MkGPUByteRange 0 8) 0)
                  drawTarget device rgba pipeline indices

||| Creates actual shaders and pipelines on a backend with the Metal source format.
||| Other backends still run the hardware-independent pipeline checks.
|||
pipelineChecks : GPUDevice -> GPUTextureFormat -> IO (Either SDLError ())
pipelineChecks device rgba = do
  formats <- ok !(getGPUDeviceShaderFormats device)
  metal <- hasGPUShaderFormat formats GPUMSL
  let config = MkGPUShaderConfig GPUMSL "vertexMain" emptyGPUShaderLayout
  bad !(withGPUShaderBytes {a = ()} device GPUVertexStage config [] (\_ => pure (Right ())))
  case metal of
    False => do
      putStrLn "SKIP: shader pipeline runtime fixture requires MSL support"
      pure (Right ())
    True => do
      let layout = MkGPUVertexLayout [MkGPUVertexBufferLayout 0 8 GPUPerVertex]
            [MkGPUVertexAttribute 0 0 GPUFloat2 0]
      let color = MkGPUColorTargetConfig rgba (Just alphaGPUBlend) (Just [GPUWriteRed, GPUWriteGreen, GPUWriteBlue, GPUWriteAlpha])
      let config : GPUGraphicsPipelineConfig = { vertices := layout, colors := [color] } (defaultGPUGraphicsPipelineConfig rgba)
      escaped <- ok !(withGPUMSLShader device GPUVertexStage "vertexMain" emptyGPUShaderLayout vertexSource $ \vertex =>
        withGPUMSLShader device GPUFragmentStage "fragmentMain" emptyGPUShaderLayout fragmentSource $ \fragment => do
          info <- ok !(getGPUShaderConfig vertex)
          assert "shader metadata" (info.entryPoint == "vertexMain")
          bad !(withGPUGraphicsPipeline {a = ()} device vertex fragment ({ colors := [] } config) (\_ => pure (Right ())))
          pipeline <- ok !(withGPUGraphicsPipeline device vertex fragment config $ \p => do
            actual <- ok !(getGPUGraphicsPipelineConfig p)
            assert "pipeline metadata" (length actual.vertices.attributes == 1 && length actual.colors == 1)
            pure (Right p))
          bad !(getGPUGraphicsPipelineConfig pipeline)
          let badRaster : GPURasterizerConfig = { depthBias := Just (MkGPUDepthBias 1.0e100 0 0) } defaultGPURasterizerConfig
          bad !(withGPUGraphicsPipeline {a = ()} device vertex fragment ({ rasterizer := badRaster } config) (\_ => pure (Right ())))
          depthFormat <- gpuTextureFormat GPU_D32_FLOAT
          depthSupported <- ok !(gpuTextureSupportsFormat device depthFormat GPUTexture2D [GPUDepthStencilTarget])
          case depthSupported of
            True => do
              let depth = MkGPUDepthStencilConfig depthFormat (Just (MkGPUDepthTest GPUCompareLess True)) Nothing
              ok !(withGPUGraphicsPipeline device vertex fragment ({ depthStencil := Just depth } config) (\_ => pure (Right ())))
              let invalidStencil : GPUDepthStencilConfig = { stencil := Just (MkGPUStencilConfig defaultGPUStencilFace defaultGPUStencilFace 255 255) } depth
              bad !(withGPUGraphicsPipeline {a = ()} device vertex fragment ({ depthStencil := Just invalidStencil } config) (\_ => pure (Right ())))
            False => pure ()
          rejected <- withGPUGraphicsPipeline {a = ()} device vertex fragment config
            (\_ => pure (Left (MkSDLError "test" "intentional pipeline callback failure")))
          case rejected of
            Left err => assert "pipeline callback error" (err.operation == "test")
            Right () => die "Expected pipeline callback failure"
          pure (Right vertex))
      bad !(getGPUShaderConfig escaped)
      ok !(withGPUMSLShader device GPUFragmentStage "fragmentMain" emptyGPUShaderLayout fragmentSource $ \fragment => do
        bad !(withGPUGraphicsPipeline {a = ()} device escaped fragment config (\_ => pure (Right ())))
        pure (Right ()))
      pure (Right ())

||| Tests claim integrity, configuration and escaped aliases on a usable device.
|||
claimChecks : GPUDevice -> Window -> IO (Either SDLError ())
claimChecks device window = do
  escaped <- ok !(withGPUWindow device window $ \claim => do
    assert "default swapchain" (!(ok !(getGPUSwapchainConfig claim)) == defaultGPUSwapchainConfig)
    assert "VSYNC supported" !(ok !(gpuWindowSupportsPresentMode claim GPUVSync))
    assert "SDR supported" !(ok !(gpuWindowSupportsComposition claim GPUSDR))
    capabilities <- ok !(getGPUSwapchainCapabilities claim)
    assert "capability snapshot" (elem GPUVSync capabilities.presentModes && elem GPUSDR capabilities.compositions)
    assert "claimed window ID" (!(ok !(getGPUWindowID claim)) == !(ok !(getWindowID window)))
    assert "claimed pixel dimensions" (positiveSize !(ok !(getGPUWindowPixelSize claim)))
    format <- ok !(getGPUSwapchainTextureFormat claim)
    assert "swapchain format" (gpuTextureFormatCode format /= 0)
    assert "swapchain color target" !(ok !(gpuTextureSupportsFormat device format GPUTexture2D [GPUColorTarget]))
    bad !(withGPUWindow {a = ()} device window (\_ => pure (Right ())))
    bad !(withRenderer {a = ()} window (Named "software") (\_ => pure (Right ())))
    bad !shutdown
    ok !(setGPUSwapchainConfig claim defaultGPUSwapchainConfig)
    immediate <- ok !(gpuWindowSupportsPresentMode claim GPUImmediate)
    if immediate
       then do
         let chosen = MkGPUSwapchainConfig GPUSDR GPUImmediate
         ok !(setGPUSwapchainConfig claim chosen)
         assert "updated swapchain" (!(ok !(getGPUSwapchainConfig claim)) == chosen)
         ok !(setGPUSwapchainConfig claim defaultGPUSwapchainConfig)
       else do
         bad !(setGPUSwapchainConfig claim (MkGPUSwapchainConfig GPUSDR GPUImmediate))
         assert "failed change not recorded" (!(ok !(getGPUSwapchainConfig claim)) == defaultGPUSwapchainConfig)
    _ <- ok !(gpuWindowSupportsComposition claim GPUHDR10ST2084)
    ok !(waitForGPUSwapchain claim)
    pure (Right claim))
  bad !(getGPUSwapchainCapabilities escaped)
  bad !(getGPUSwapchainTextureFormat escaped)
  bad !(setGPUSwapchainConfig escaped defaultGPUSwapchainConfig)
  rejected <- withGPUWindow {a = ()} device window (\_ => pure (Left (MkSDLError "test" "intentional GPU claim failure")))
  case rejected of
    Left err => assert "original claim error" (err.operation == "test")
    Right () => die "Expected GPU claim failure"
  ok !(withGPUWindow device window $ \claim => do
    assert "claim resets configuration" (!(ok !(getGPUSwapchainConfig claim)) == defaultGPUSwapchainConfig)
    pure (Right ()))
  pure (Right ())

||| Exercises acquisition and error cleanup on a visible claimed window.
|||
frameChecks : GPUDevice -> Window -> IO (Either SDLError ())
frameChecks device window = withGPUWindow device window $ \claim => do
  ok !pumpEvents
  frame <- ok !(withGPUFrame device claim GPUTryFrame $ \cmd, image => do
    info <- ok !(getGPUSwapchainImageInfo image)
    assert "drawable extent" (info.width > 0 && info.height > 0)
    bad !(waitForGPUSwapchain claim)
    bad !(setGPUSwapchainConfig claim defaultGPUSwapchainConfig)
    ok !(withGPUSwapchainPass cmd image GPUClear (MkGPUClearColor 0 0 0 1) Nothing
      (\_ => pure (Right ())))
    pure (Right image))
  case frame of
    Nothing => putStrLn "SKIP: GPU window did not supply a drawable"
    Just image => bad !(getGPUSwapchainImageInfo image)
  rejectedFrame <- withGPUFrame {a = ()} device claim GPUTryFrame $ \cmd, image =>
    withGPUSwapchainPass cmd image GPUClear (MkGPUClearColor 0 0 0 1) Nothing $ \_ =>
      pure (Left (MkSDLError "test" "intentional frame callback failure"))
  case rejectedFrame of
    Left err => assert "original frame callback error" (err.operation == "test")
    Right Nothing => pure ()
    Right (Just ()) => die "Expected frame callback failure"
  pure (Right ())

||| Exercises checked buffer and texture transfers on a real GPU.
|||
resourceChecks : GPUDevice -> GPUTextureFormat -> IO (Either SDLError ())
resourceChecks device rgba = do
  let whole = MkGPUByteRange 0 16
  let texture = MkGPUTextureConfig GPUTexture2D rgba [GPUSampler] 2 2 1 1 GPUSamples1
  let region = fullGPUImageRegion texture 0 0
  escaped <- ok !(withGPUBuffer device 16 [GPUVertexBuffer] $ \source =>
    withGPUBuffer device 16 [GPUVertexBuffer] $ \target =>
      withGPUTransferBuffer device GPUUpload 16 $ \up =>
        withGPUTransferBuffer device GPUDownload 16 $ \down =>
          withBytes 16 $ \input =>
            withBytes 16 $ \output => do
              bad !(readGPUTransferBuffer down output 0 whole)
              bad !(uploadGPUBuffer up source whole 0)
              ok !(writeByte input FZ 37)
              ok !(writeByte input (FS FZ) 91)
              ok !(writeGPUTransferBuffer up input 0 whole)
              bad !(uploadGPUBuffer up source (MkGPUByteRange 0 17) 0)
              bad !(uploadGPUBuffer up source (MkGPUByteRange 1 4) 0)
              ok !(uploadGPUBuffer up source whole 0)
              bad !(copyGPUBuffer source source whole 0)
              ok !(copyGPUBuffer source target whole 0)
              ok !(downloadGPUBuffer target down whole 0)
              ok !(readGPUTransferBuffer down output 0 whole)
              assert "buffer transfer bytes" (!(ok !(readByte output FZ)) == 37 &&
                !(ok !(readByte output (FS FZ))) == 91)
              ok !(downloadGPUBuffer target down (MkGPUByteRange 0 4) 4)
              bad !(readGPUTransferBuffer down output 0 whole)
              ok !(readGPUTransferBuffer down output 0 (MkGPUByteRange 4 4))
              assert "buffer offset" (!(ok !(readByte output FZ)) == 37)
              ok !(withGPUTexture device texture $ \a =>
                withGPUTexture device texture $ \b => do
                  bad !(uploadGPUTexture up a 1 region)
                  ok !(uploadGPUTexture up a 0 region)
                  bad !(copyGPUTexture a a 0 0 0 0)
                  ok !(copyGPUTexture a b 0 0 0 0)
                  ok !(downloadGPUTexture b down region 0)
                  ok !(readGPUTransferBuffer down output 0 whole)
                  assert "texture transfer bytes" (!(ok !(readByte output FZ)) == 37 &&
                    !(ok !(readByte output (FS FZ))) == 91)
                  pure (Right ()))
              pure (Right target))
  bad !(unsafeWithGPUBufferPtr "test" escaped (\_, _ => pure (Right ())))
  closedTexture <- ok !(withGPUTexture device texture (\t => pure (Right t)))
  bad !(getGPUTextureConfig closedTexture)
  closedTransfer <- ok !(withGPUTransferBuffer device GPUUpload 16 (\t => pure (Right t)))
  ok !(withBytes 16 $ \bytes => do
    bad !(writeGPUTransferBuffer closedTransfer bytes 0 whole)
    pure (Right ()))
  bad !(withGPUBuffer {a = ()} device 0 [GPUVertexBuffer] (\_ => pure (Right ())))
  callback <- withGPUBuffer {a = ()} device 16 [GPUVertexBuffer]
    (\_ => pure (Left (MkSDLError "test" "intentional GPU resource failure")))
  case callback of
    Left err => assert "original GPU resource error" (err.operation == "test")
    Right () => die "Expected GPU resource failure"
  sampler <- ok !(withGPUSampler device defaultGPUSamplerConfig (\s => pure (Right s)))
  bad !(unsafeWithGPUSamplerPtr "test" sampler (\_, _ => pure (Right ())))
  bad !(withGPUSampler {a = ()} device ({ minLOD := 2, maxLOD := 1 } defaultGPUSamplerConfig)
    (\_ => pure (Right ())))
  pure (Right ())

||| Checks compute sizes and indirect buffer arithmetic without native allocation.
|||
computeSelectors : IO ()
computeSelectors = do
  let layout = MkGPUComputeLayout 0 0 1 0 1 1
  let config = MkGPUComputePipelineConfig GPUMSL "computeMain" layout (MkGPUComputeSize 8 8 1)
  assert "compute valid metadata" (validGPUComputePipelineConfig 64 config)
  assert "compute zero threads" (not (validGPUComputeThreads (MkGPUComputeSize 0 1 1)))
  assert "compute thread product" (not (validGPUComputeThreads (MkGPUComputeSize 1024 2 1)))
  assert "compute shader count" (not (validGPUComputePipelineConfig 64 ({ layout := { writeBuffers := 9 } layout } config)))
  assert "compute empty code" (not (validGPUComputePipelineConfig 0 config))
  assert "compute dispatch Uint32" (validGPUComputeDispatch (MkGPUComputeSize 4294967295 1 1))
  assert "compute dispatch overflow" (not (validGPUComputeDispatch (MkGPUComputeSize 4294967296 1 1)))
  assert "compute indirect range" (validGPUComputeIndirect 4294967295 4294967280)
  assert "compute indirect overflow" (not (validGPUComputeIndirect 4294967295 4294967288))
  assert "compute indirect alignment" (not (validGPUComputeIndirect 16 1))

||| Metal kernel with a uniform, a read-only input and a writable output.
|||
computeSource : String
computeSource = "#include <metal_stdlib>\nusing namespace metal;\n" ++
  "kernel void computeMain(constant uint& bias [[buffer(0)]], device const uint* input [[buffer(1)]], " ++
  "device uint* output [[buffer(2)]], uint i [[thread_position_in_grid]]) { output[i] = input[i] + bias; }"

||| Checks dispatch, error paths and post-submission bytes.
|||
computeBuffers : GPUDevice -> GPUComputePipeline -> IO (Either SDLError ())
computeBuffers device pipeline =
  withGPUBuffer device 4 [GPUComputeBufferRead] $ \input =>
    withGPUBuffer device 4 [GPUComputeBufferWrite] $ \output =>
      withGPUTransferBuffer device GPUUpload 4 $ \up =>
        withGPUTransferBuffer device GPUDownload 4 $ \down =>
          withBytes 4 $ \bytes => do
            let whole = MkGPUByteRange 0 4
            ok !(writeByte bytes FZ 37)
            ok !(writeGPUTransferBuffer up bytes 0 whole)
            ok !(uploadGPUBuffer up input whole 0)
            ok !(writeByte bytes FZ 5)
            escaped <- ok !(withGPUCommandBuffer device $ \cmd => do
              bad !(withGPUComputePass {a = ()} cmd [] [MkGPUComputeBufferBinding input False] (\_ => pure (Right ())))
              let targets = [MkGPUComputeBufferBinding output False]
              bad !(withGPUComputePass {a = ()} cmd [] (targets ++ targets) (\_ => pure (Right ())))
              pass <- ok !(withGPUComputePass cmd [] targets $ \pass => do
                bad !(dispatchGPUCompute pass (MkGPUComputeSize 1 1 1))
                bad !(withGPUComputePass {a = ()} cmd [] targets (\_ => pure (Right ())))
                ok !(bindGPUComputePipeline pass pipeline)
                bad !(dispatchGPUCompute pass (MkGPUComputeSize 1 1 1))
                bad !(bindGPUComputeStorageBuffer pass 0 output)
                bad !(bindGPUComputeStorageBuffer pass 1 input)
                ok !(bindGPUComputeStorageBuffer pass 0 input)
                bad !(pushGPUComputeUniformData pass 0 bytes (MkGPUByteRange 0 3))
                ok !(pushGPUComputeUniformData pass 0 bytes whole)
                bad !(dispatchGPUCompute pass (MkGPUComputeSize 0 1 1))
                bad !(dispatchGPUComputeIndirect pass input 0)
                ok !(dispatchGPUCompute pass (MkGPUComputeSize 1 1 1))
                pure (Right pass))
              bad !(dispatchGPUCompute pass (MkGPUComputeSize 1 1 1))
              pure (Right cmd))
            bad !(withGPUComputePass {a = ()} escaped [] [] (\_ => pure (Right ())))
            ok !(downloadGPUBuffer output down whole 0)
            ok !(readGPUTransferBuffer down bytes 0 whole)
            assert "compute output" (!(ok !(readByte bytes FZ)) == 42)
            ok !(withGPUBuffer device 12 [GPUIndirectBuffer] $ \indirect =>
              withGPUTransferBuffer device GPUUpload 12 $ \indirectUp =>
                withBytes 12 $ \groups => do
                  ok !(writeByte groups FZ 1)
                  ok !(writeByte groups (FS (FS (FS (FS FZ)))) 1)
                  ok !(writeByte groups (FS (FS (FS (FS (FS (FS (FS (FS FZ)))))))) 1)
                  ok !(writeGPUTransferBuffer indirectUp groups 0 (MkGPUByteRange 0 12))
                  ok !(uploadGPUBuffer indirectUp indirect (MkGPUByteRange 0 12) 0)
                  ok !(writeByte bytes FZ 6)
                  withGPUCommandBuffer device $ \cmd =>
                    withGPUComputePass cmd [] [MkGPUComputeBufferBinding output False] $ \pass => do
                      ok !(bindGPUComputePipeline pass pipeline)
                      ok !(bindGPUComputeStorageBuffer pass 0 input)
                      ok !(pushGPUComputeUniformData pass 0 bytes whole)
                      bad !(dispatchGPUComputeIndirect pass indirect 4)
                      dispatchGPUComputeIndirect pass indirect 0)
            ok !(downloadGPUBuffer output down whole 0)
            ok !(readGPUTransferBuffer down bytes 0 whole)
            assert "indirect compute output" (!(ok !(readByte bytes FZ)) == 43)
            cancelled <- withGPUCommandBuffer {a = ()} device $ \cmd =>
              withGPUComputePass cmd [] [MkGPUComputeBufferBinding output False] $ \pass => do
                ok !(bindGPUComputePipeline pass pipeline)
                ok !(bindGPUComputeStorageBuffer pass 0 input)
                ok !(pushGPUComputeUniformData pass 0 bytes whole)
                ok !(dispatchGPUCompute pass (MkGPUComputeSize 1 1 1))
                pure (Left (MkSDLError "test" "cancel compute dispatch"))
            case cancelled of
              Left err => assert "compute cancellation error" (err.operation == "test")
              Right () => die "Expected compute cancellation"
            ok !(downloadGPUBuffer output down whole 0)
            ok !(readGPUTransferBuffer down bytes 0 whole)
            assert "cancelled compute output" (!(ok !(readByte bytes FZ)) == 43)
            pure (Right ())

||| Writes an RGBA storage image on formats that support compute writes.
|||
computeTextureChecks : GPUDevice -> GPUTextureFormat -> IO (Either SDLError ())
computeTextureChecks device rgba = do
  supported <- ok !(gpuTextureSupportsFormat device rgba GPUTexture2D [GPUComputeStorageWrite])
  case supported of
    False => do
      putStrLn "SKIP: RGBA storage texture writes unsupported"
      pure (Right ())
    True => do
      let config = MkGPUTextureConfig GPUTexture2D rgba [GPUComputeStorageWrite] 2 2 1 1 GPUSamples1
      let source = "#include <metal_stdlib>\nusing namespace metal;\n" ++
            "kernel void fillTexture(texture2d<float, access::write> output [[texture(0)]], " ++
            "uint2 xy [[thread_position_in_grid]]) { output.write(float4(0, 1, 0, 1), xy); }"
      let layout = MkGPUComputeLayout 0 0 0 1 0 0
      withGPUMSLComputePipeline device "fillTexture" layout (MkGPUComputeSize 1 1 1) source $ \pipeline =>
        withGPUTexture device config $ \texture =>
          withGPUTexture device (MkGPUTextureConfig GPUTexture2D rgba [GPUColorTarget] 2 2 1 1 GPUSamples1) $ \target => do
            ok !(withGPUCommandBuffer device $ \cmd => do
              let binding = MkGPUComputeTextureBinding texture 0 0 False
              bad !(withGPUComputePass {a = ()} cmd [MkGPUComputeTextureBinding texture 1 0 False] [] (\_ => pure (Right ())))
              bad !(withGPUComputePass {a = ()} cmd [binding, binding] [] (\_ => pure (Right ())))
              withGPUComputePass cmd [binding] [] $ \pass => do
                let color = MkGPUColorAttachment target (MkGPUClearColor 0 0 0 1) GPUClear GPUStoreColor
                bad !(withGPURenderPass {a = ()} cmd [color] Nothing (\_ => pure (Right ())))
                ok !(bindGPUComputePipeline pass pipeline)
                dispatchGPUCompute pass (MkGPUComputeSize 2 2 1))
            withGPUTransferBuffer device GPUDownload 16 $ \down =>
              withBytes 16 $ \bytes => do
                ok !(downloadGPUTexture texture down (fullGPUImageRegion config 0 0) 0)
                ok !(readGPUTransferBuffer down bytes 0 (MkGPUByteRange 0 16))
                assert "compute texture output" (!(ok !(readByte bytes FZ)) == 0 &&
                  !(ok !(readByte bytes (FS FZ))) == 255 &&
                  !(ok !(readByte bytes (FS (FS FZ)))) == 0 &&
                  !(ok !(readByte bytes (FS (FS (FS FZ))))) == 255)
                pure (Right ())

||| Runs the compute shader fixture on Metal, with pure tests on all backends.
|||
computeChecks : GPUDevice -> GPUTextureFormat -> IO (Either SDLError ())
computeChecks device rgba = do
  formats <- ok !(getGPUDeviceShaderFormats device)
  msl <- hasGPUShaderFormat formats GPUMSL
  let layout = MkGPUComputeLayout 0 0 1 0 1 1
  let threads = MkGPUComputeSize 1 1 1
  bad !(withGPUComputePipelineBytes {a = ()} device
    (MkGPUComputePipelineConfig GPUMSL "computeMain" layout threads) [] (\_ => pure (Right ())))
  case msl of
    False => do
      putStrLn "SKIP: GPU compute fixture requires MSL support"
      pure (Right ())
    True => do
      escaped <- ok !(withGPUMSLComputePipeline device "computeMain" layout threads computeSource $ \pipeline => do
        info <- ok !(getGPUComputePipelineConfig pipeline)
        assert "compute pipeline metadata" (info.layout.writeBuffers == 1 && info.threads.x == 1)
        ok !(computeBuffers device pipeline)
        pure (Right pipeline))
      bad !(getGPUComputePipelineConfig escaped)
      computeTextureChecks device rgba

||| Exercises a real backend only when the runtime supports the configuration.
|||
runtimeChecks : List String -> GPUDeviceConfig -> IO (Either SDLError ())
runtimeChecks drivers config = do
  escaped <- ok !(withGPUDevice config $ \device => do
    driver <- ok !(getGPUDeviceDriver device)
    assert "selected backend compiled" (elem driver drivers)
    formats <- ok !(getGPUDeviceShaderFormats device)
    assert "supported shaders" (formats.bits /= 0)
    info <- ok !(getGPUDeviceInfo device)
    assert "backend info" (info.backend == driver && info.shaderFormats == formats)
    let windowConfig = MkWindowConfig "Idris2 GPU checks" (MkSize 160 120) [Hidden, Resizable]
    rgba <- gpuTextureFormat GPU_R8G8B8A8_UNORM
    assert "RGBA sampling" !(ok !(gpuTextureSupportsFormat device rgba GPUTexture2D [GPUSampler]))
    ok !(resourceChecks device rgba)
    ok !(pipelineChecks device rgba)
    ok !(commandChecks device rgba)
    ok !(drawChecks device rgba)
    ok !(computeChecks device rgba)
    _ <- ok !(gpuTextureSupportsSampleCount device rgba GPUSamples4)
    bad !(gpuTextureSupportsFormat device rgba GPUTexture2D [])
    bad !(setGPUAllowedFramesInFlight device 0)
    bad !(setGPUAllowedFramesInFlight device 4)
    bad !(setGPUAllowedFramesInFlight device 4294967297)
    ok !(setGPUFrameLimit device GPUOneFrame)
    ok !(setGPUFrameLimit device GPUTwoFrames)
    ok !(setGPUFrameLimit device GPUThreeFrames)
    ok !(setGPUFrameLimit device GPUTwoFrames)
    ok !(withWindow windowConfig (claimChecks device))
    ok !(withWindow (MkWindowConfig "Idris2 GPU frame checks" (MkSize 160 120) [Resizable]) (frameChecks device))
    ok !(withWindow windowConfig $ \window =>
      withRenderer window (Named "software") $ \_ => do
        bad !(withGPUWindow {a = ()} device window (\_ => pure (Right ())))
        pure (Right ()))
    ok !(waitForGPUIdle device)
    bad !shutdown
    pure (Right device))
  bad !(getGPUDeviceDriver escaped)
  bad !(waitForGPUIdle escaped)
  rejected <- withGPUDevice {a = ()} config (\_ => pure (Left (MkSDLError "test" "intentional GPU device failure")))
  case rejected of
    Left err => assert "original device error" (err.operation == "test")
    Right () => die "Expected GPU device failure"
  pure (Right ())

||| Reports an unavailable hardware path, or fails if strict GPU testing is requested.
|||
skipGPU : Bool -> String -> IO (Either SDLError ())
skipGPU True reason = pure (Left (MkSDLError "GPU tests required" reason))
skipGPU False reason = do
  putStrLn ("SKIP: GPU runtime checks: " ++ reason)
  pure (Right ())

||| Runs deterministic checks and conditionally requires a usable GPU backend.
|||
export
gpuChecks : IO ()
gpuChecks = do
  drivers <- selectorChecks
  pipelineSelectors
  commandSelectors
  computeSelectors
  strict <- getEnv "SDL3_TEST_GPU"
  let required = strict == Just "1"
  let config = { debugMode := False, verbose := False } (defaultGPUDeviceConfig portableGPUShaderFormats)
  ok !(withSDL [SDL3.Init.Video] $ do
    videoDriver <- ok !getCurrentVideoDriver
    bad !(gpuSupportsConfig (defaultGPUDeviceConfig []))
    bad !(withGPUDevice {a = ()} (defaultGPUDeviceConfig []) (\_ => pure (Right ())))
    if videoDriver == Just "dummy" || videoDriver == Just "offscreen"
       then skipGPU required "video backend does not provide desktop GPU swapchains"
       else do
         _ <- ok !(gpuSupportsShaderFormats GPUAutomatic portableGPUShaderFormats)
         available <- ok !(gpuSupportsConfig config)
         if available then runtimeChecks drivers config
                      else skipGPU required "no compatible runtime GPU configuration")
  assert "video subsystem released" (!(initialized [SDL3.Init.Video]) == 0)
