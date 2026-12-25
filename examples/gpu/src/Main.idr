module Main

import SDL3
import Data.Fin
import Data.Maybe
import System

%default covering

||| Sequences a fallible operation without exiting an active resource scope.
|||
andThen : {0 input, output : Type} -> IO (Either SDLError input) -> (input -> IO (Either SDLError output)) -> IO (Either SDLError output)
andThen operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Checks whether an event asks the example to close.
|||
requestsClose : Event -> Bool
requestsClose event = case event.kind of
  QuitRequested => True
  WindowCloseRequested => True
  _ => False

||| Records triangle frames while polling events and skipping unavailable drawables.
|||
renderTriangle : Nat -> Nat -> GPUDevice -> GPUWindow -> GPUGraphicsPipeline -> IO (Either SDLError ())
renderTriangle Z frames _ _ _ = do
  putStrLn ("Presented triangle frames: " ++ show frames)
  pure (Right ())
renderTriangle (S fuel) frames device claim pipeline =
  andThen (pollEvents 64) $ \events =>
    if any requestsClose events then pure (Right ())
      else andThen (withGPUFrame device claim GPUTryFrame $ \cmd, image =>
        withGPUSwapchainPass cmd image GPUClear (MkGPUClearColor 0.04 0.06 0.10 1) Nothing $ \pass =>
          andThen (bindGPUGraphicsPipeline pass pipeline) $ \_ =>
            drawGPUPrimitives pass 3 1 0 0) $ \result => do
              delay 16
              renderTriangle fuel (maybe frames (const (S frames)) result) device claim pipeline

||| Creates a graphics pipeline and presents a vertex-ID triangle on Metal.
||| Other backends need shader assets in their supported binary format.
|||
pipelineProbe : GPUDevice -> GPUWindow -> GPUTextureFormat -> IO (Either SDLError ())
pipelineProbe device claim format =
  andThen (getGPUDeviceShaderFormats device) $ \formats => do
    msl <- hasGPUShaderFormat formats GPUMSL
    case msl of
      False => do
        putStrLn "Skipping MSL triangle on this backend"
        pure (Right ())
      True => do
        let vertex = "#include <metal_stdlib>\nusing namespace metal;\nvertex float4 vertexMain(uint id [[vertex_id]]) { float2 p[3] = {float2(-0.8,-0.8),float2(0.8,-0.8),float2(0,0.8)}; return float4(p[id],0,1); }"
        let fragment = "#include <metal_stdlib>\nusing namespace metal;\nfragment float4 fragmentMain() { return float4(0.25, 0.70, 0.95, 1.0); }"
        withGPUMSLShader device GPUVertexStage "vertexMain" emptyGPUShaderLayout vertex $ \vs =>
          withGPUMSLShader device GPUFragmentStage "fragmentMain" emptyGPUShaderLayout fragment $ \fs =>
            withGPUGraphicsPipeline device vs fs (defaultGPUGraphicsPipelineConfig format) $ \pipeline => do
              putStrLn "Graphics pipeline created, rendering triangle"
              renderTriangle 180 0 device claim pipeline

||| Prints swapchain capabilities and its current native texture format.
|||
inspectWindow : GPUDevice -> GPUWindow -> IO (Either SDLError ())
inspectWindow device claim =
  andThen (getGPUSwapchainTextureFormat claim) $ \format =>
    andThen (getGPUWindowPixelSize claim) $ \extent =>
      andThen (getGPUSwapchainCapabilities claim) $ \caps => do
        putStrLn ("Swapchain texture format: " ++ show format)
        putStrLn ("Window pixel dimensions: " ++ show extent)
        putStrLn ("Immediate mode supported: " ++ show (elem GPUImmediate caps.presentModes))
        putStrLn ("Mailbox mode supported: " ++ show (elem GPUMailbox caps.presentModes))
        putStrLn ("HDR10 supported: " ++ show (elem GPUHDR10ST2084 caps.compositions))
        andThen (setGPUSwapchainConfig claim defaultGPUSwapchainConfig) $ \_ =>
          andThen (getGPUSwapchainTextureFormat claim) (pipelineProbe device claim)

||| Uploads four bytes and reads them back after GPU execution completes.
|||
transferProbe : GPUDevice -> IO (Either SDLError ())
transferProbe device =
  withGPUBuffer device 4 [GPUVertexBuffer] $ \buffer =>
    withGPUTransferBuffer device GPUUpload 4 $ \upload =>
      withGPUTransferBuffer device GPUDownload 4 $ \download =>
        withBytes 4 $ \input =>
          withBytes 4 $ \output =>
            andThen (writeByte input FZ 42) $ \_ =>
              andThen (writeGPUTransferBuffer upload input 0 (MkGPUByteRange 0 4)) $ \_ =>
                andThen (uploadGPUBuffer upload buffer (MkGPUByteRange 0 4) 0) $ \_ =>
                  andThen (downloadGPUBuffer buffer download (MkGPUByteRange 0 4) 0) $ \_ =>
                    andThen (readGPUTransferBuffer download output 0 (MkGPUByteRange 0 4)) $ \_ =>
                      andThen (readByte output FZ) $ \value => do
                        putStrLn ("GPU buffer round trip: " ++ show value)
                        if value == 42 then pure (Right ())
                          else pure (Left (MkSDLError "GPU buffer round trip" "Unexpected byte"))

||| Prints GPU hardware capabilities and creates a scoped swapchain.
|||
inspectGPU : IO (Either SDLError ())
inspectGPU = andThen getGPUDrivers $ \drivers => do
  putStrLn ("Compiled GPU backends: " ++ show drivers)
  let config = { debugMode := False, verbose := False } (defaultGPUDeviceConfig portableGPUShaderFormats)
  withGPUDevice config $ \device =>
    andThen (getGPUDeviceInfo device) $ \info => do
      putStrLn ("GPU backend: " ++ info.backend)
      putStrLn ("GPU name: " ++ fromMaybe "not reported" info.deviceName)
      putStrLn ("Supported shader flags: " ++ show info.shaderFormats.bits)
      rgba <- gpuTextureFormat GPU_R8G8B8A8_UNORM
      andThen (gpuTextureSupportsSampleCount device rgba GPUSamples4) $ \multisample => do
        putStrLn ("RGBA8 MSAA 4x supported: " ++ show multisample)
        andThen (transferProbe device) $ \_ =>
          withWindow (MkWindowConfig "Idris2 SDL3 GPU triangle" (MkSize 640 480) [Resizable]) $ \window =>
            withGPUWindow device window (inspectWindow device)

||| Runs the capability probe on the application main thread.
|||
main : IO ()
main = do
  case !prepareMain of
    Left err => die (show err)
    Right () => do
      result <- withSDL [SDL3.Init.Events] inspectGPU
      stopped <- shutdown
      case (result, stopped) of
        (Left err, _) => die (show err)
        (_, Left err) => die (show err)
        (Right (), Right ()) => pure ()
