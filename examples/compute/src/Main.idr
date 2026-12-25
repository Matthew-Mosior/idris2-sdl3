module Main

import Data.Fin
import SDL3
import System

%default covering

||| Sequences a fallible operation without exiting a resource scope.
|||
andThen : {0 input, output : Type} -> IO (Either SDLError input) -> (input -> IO (Either SDLError output)) -> IO (Either SDLError output)
andThen operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Runs a single Metal compute workgroup and reads its four output bytes.
|||
compute : GPUDevice -> IO (Either SDLError ())
compute device =
  andThen (getGPUDeviceShaderFormats device) $ \formats => do
    msl <- hasGPUShaderFormat formats GPUMSL
    case msl of
      False => pure (Left (MkSDLError "compute example" "The example requires Metal shader source support"))
      True => do
        let source = "#include <metal_stdlib>\nusing namespace metal;\n" ++
              "kernel void fill(device uint* output [[buffer(0)]]) { output[0] = 0x2A2A2A2A; }"
        let layout = MkGPUComputeLayout 0 0 0 0 1 0
        withGPUMSLComputePipeline device "fill" layout (MkGPUComputeSize 1 1 1) source $ \pipeline =>
          withGPUBuffer device 4 [GPUComputeBufferWrite] $ \buffer =>
            andThen (withGPUCommandBuffer device $ \cmd =>
              withGPUComputePass cmd [] [MkGPUComputeBufferBinding buffer False] $ \pass =>
                andThen (bindGPUComputePipeline pass pipeline) $ \_ =>
                  dispatchGPUCompute pass (MkGPUComputeSize 1 1 1)) $ \_ =>
              withGPUTransferBuffer device GPUDownload 4 $ \down =>
                withBytes 4 $ \bytes => do
                  let whole = MkGPUByteRange 0 4
                  andThen (downloadGPUBuffer buffer down whole 0) $ \_ =>
                    andThen (readGPUTransferBuffer down bytes 0 whole) $ \_ =>
                      andThen (readByte bytes FZ) $ \first => do
                        putStrLn ("Computed first byte: " ++ show first)
                        if first == 42 then pure (Right ())
                          else pure (Left (MkSDLError "compute example" "Unexpected buffer output"))

||| Runs the example on a device supporting Metal compute source.
|||
main : IO ()
main = do
  result <- withSDL [SDL3.Init.Video] $
    withGPUDevice (defaultGPUDeviceConfig [GPUMSL]) compute
  case result of
    Left err => die (show err)
    Right () => pure ()
