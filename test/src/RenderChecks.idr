module RenderChecks

import SDL3
import Data.Fin
import Data.List
import System

%default covering

||| Fails on a false assertion.
|||
checkTrue : String -> Bool -> IO ()
checkTrue label True = pure ()
checkTrue label False = die ("FAILED: " ++ label)

||| Extracts a successful result.
|||
expect : Either SDLError a -> IO a
expect (Right value) = pure value
expect (Left err) = die (show err)

||| Requires a structured error.
|||
expectFailure : Either SDLError a -> IO ()
expectFailure (Left _) = pure ()
expectFailure (Right _) = die "Expected SDL rendering failure"

||| A hidden window configuration for deterministic software renderer tests.
|||
config : WindowConfig
config = MkWindowConfig "SDL3 Phase 2B" (MkSize 64 64) [Hidden]

||| A small streaming texture configuration.
|||
streamConfig : TextureConfig
streamConfig = MkTextureConfig RGBA32 Streaming (MkSize 2 2)

||| A larger render target configuration.
|||
targetConfig : TextureConfig
targetConfig = MkTextureConfig RGBA32 Target (MkSize 16 16)

||| A small colored triangle.
|||
triangle : Triangle
triangle = MkTriangle (vertex 4 4) (vertex 12 4) (vertex 4 12)
  where
    vertex : Double -> Double -> Vertex
    vertex x y = MkVertex (MkFPoint x y) (MkColor 0 0 255 255) (MkFPoint 0 0)

||| Checks actual output from a streaming texture and native geometry.
|||
textureChecks : Renderer -> Texture -> IO (Either SDLError Texture)
textureChecks renderer texture = do
  expect !(setTextureScaleMode texture Nearest)
  scale <- expect !(getTextureScaleMode texture)
  case scale of
    Nearest => pure ()
    _ => die "Expected nearest filter"
  expect !(setTextureBlendMode texture BlendNone)
  blend <- expect !(getTextureBlendMode texture)
  expectedBlend <- blendModeCode BlendNone
  checkTrue "texture blend mode" (blend == expectedBlend)
  expect !(setTextureColorMod texture 255 255 255)
  expect !(setTextureAlphaMod texture 255)
  alpha <- expect !(getTextureAlphaMod texture)
  checkTrue "alpha modulation" (alpha == 255)
  expect !(withBytes 16 $ \bytes => do
    expect !(writeByte bytes FZ 255)
    expect !(writeByte bytes (FS (FS (FS FZ))) 255)
    expectFailure !(updateTexture texture Nothing bytes 7)
    expectFailure !(updateTexture texture (Just (MkRect 1 0 2 2)) bytes 8)
    expectFailure !(updateTexture texture Nothing bytes 12)
    expect !(updateTexture texture Nothing bytes 8)
    uploadStreamingTexture texture Nothing bytes 8)
  escaped <- expect !(withBytes 16 $ \bytes => pure (Right bytes))
  expectFailure !(updateTexture texture Nothing escaped 8)
  expectFailure !(withRenderTarget renderer (Just texture) (pure (Right ())))
  target <- expect !(withTexture renderer targetConfig $ \target => do
    expect !(withRenderTarget renderer (Just target) $ do
      expect !(setRenderDrawColor renderer (MkColor 0 0 0 255))
      expect !(renderClear renderer)
      expect !(renderTexture renderer texture Nothing (Just (MkFRect 0 0 2 2)))
      color <- expect !(readRenderPixel renderer (MkPoint 0 0))
      checkTrue "uploaded red pixel" (color == MkColor 255 0 0 255)
      expectFailure !(renderTexture renderer target Nothing Nothing)
      expect !(renderGeometry renderer Nothing [triangle])
      blue <- expect !(readRenderPixel renderer (MkPoint 5 5))
      checkTrue "triangle pixel" (blue == MkColor 0 0 255 255)
      expectFailure !(withRenderTarget {a = ()} renderer Nothing
                       (pure (Left (MkSDLError "test" "intentional"))))
      size <- expect !(getCurrentRenderOutputSize renderer)
      checkTrue "nested target restored" (size == MkSize 16 16)
      pure (Right ()))
    pure (Right target))
  expectFailure !(getTextureSize target)
  expectFailure !(withRenderTarget renderer (Just target) (pure (Right ())))
  pure (Right texture)

||| Exercises renderer state and resource ordering on a named software backend.
|||
rendererChecks : Window -> IO (Either SDLError Renderer)
rendererChecks window = withRenderer window (Named "software") $ \renderer => do
  name <- expect !(getRendererName renderer)
  checkTrue "software driver" (name == "software")
  output <- expect !(getRenderOutputSize renderer)
  checkTrue "positive output" (positiveSize output)
  expect !(setRenderDrawColor renderer (MkColor 12 34 56 255))
  color <- expect !(getRenderDrawColor renderer)
  checkTrue "draw color round trip" (color == MkColor 12 34 56 255)
  expect !(setRenderViewport renderer (Just (MkRect 0 0 32 32)))
  viewport <- expect !(getRenderViewport renderer)
  checkTrue "viewport" (viewport == MkRect 0 0 32 32)
  expect !(setRenderViewport renderer Nothing)
  expect !(setRenderClipRect renderer (Just (MkRect 0 0 8 8)))
  enabled <- expect !(renderClipEnabled renderer)
  checkTrue "clip enabled" enabled
  expect !(setRenderClipRect renderer Nothing)
  expectFailure !(setRenderScale renderer (MkFPoint 0 1))
  expect !(setRenderScale renderer (MkFPoint 1 1))
  expect !(setRenderLogicalPresentation renderer (Presented (MkSize 32 32) Letterbox))
  expect !(setRenderLogicalPresentation renderer Disabled)
  expectFailure !(withTexture {a = ()} renderer (MkTextureConfig RGBA32 Static (MkSize 0 1))
                    (\_ => pure (Right ())))
  texture <- expect !(withTexture renderer streamConfig (textureChecks renderer))
  expectFailure !(getTextureSize texture)
  expectFailure !(renderTexture renderer texture Nothing Nothing)
  expectFailure !(withTexture {a = ()} renderer streamConfig
                    (\_ => pure (Left (MkSDLError "test" "intentional"))))
  expect !(withTexture renderer targetConfig $ \target => do
    expectFailure !(withRenderTarget {a = ()} renderer (Just target)
                     (pure (Left (MkSDLError "test" "target action failed"))))
    current <- expect !(getCurrentRenderOutputSize renderer)
    checkTrue "window target restored" (current == output)
    expect !(withWindow config $ \otherWindow =>
      withRenderer otherWindow (Named "software") $ \otherRenderer => do
        expectFailure !(renderTexture otherRenderer target Nothing Nothing)
        expectFailure !(withRenderTarget otherRenderer (Just target) (pure (Right ())))
        pure (Right ()))
    pure (Right ()))
  expect !(setRenderDrawColor renderer (MkColor 0 0 0 255))
  expect !(renderClear renderer)
  expect !(renderPoint renderer (MkFPoint 1 1))
  expect !(renderLine renderer (MkFPoint 0 0) (MkFPoint 4 4))
  expect !(renderRect renderer (Just (MkFRect 0 0 8 8)))
  expect !(renderFillRect renderer (Just (MkFRect 8 8 4 4)))
  expect !(renderPoints renderer [MkFPoint 1 1, MkFPoint 2 2])
  expect !(renderLines renderer [MkFPoint 1 1, MkFPoint 2 2, MkFPoint 3 3])
  expect !(renderRects renderer [MkFRect 1 1 2 2])
  expect !(renderFillRects renderer [MkFRect 3 3 2 2])
  expect !(renderPresent renderer)
  expectFailure !shutdown
  pure (Right renderer)

||| Runs rendering checks, including renderer and window aliases after closure.
|||
export
renderChecks : IO ()
renderChecks = do
  drivers <- expect !getRenderDrivers
  checkTrue "software compiled in" (elem "software" drivers)
  window <- expect !(withWindow config $ \window => do
    renderer <- expect !(rendererChecks window)
    expectFailure !(getRendererName renderer)
    expectFailure !(withTexture {a = ()} renderer streamConfig (\_ => pure (Right ())))
    expectFailure !(withRenderer {a = ()} window (Named "software")
                      (\_ => pure (Left (MkSDLError "test" "intentional"))))
    pure (Right window))
  expectFailure !(withRenderer {a = ()} window Automatic (\_ => pure (Right ())))
  flags <- initialized [SDL3.Init.Video]
  checkTrue "renderer scopes released video" (flags == 0)
