module SurfaceChecks

import SDL3
import Data.Fin
import System

%default covering

||| Asserts a test condition.
|||
checkTrue : String -> Bool -> IO ()
checkTrue label True = pure ()
checkTrue label False = die ("FAILED: " ++ label)

||| Extracts success or aborts the test process.
|||
expect : Either SDLError a -> IO a
expect (Left err) = die (show err)
expect (Right a) = pure a

||| Requires an explicit returned error.
|||
expectFailure : Either SDLError a -> IO ()
expectFailure (Left _) = pure ()
expectFailure (Right _) = die "Expected SDL surface failure"

||| Tests native format metadata and checked pixel conversion.
|||
pixelChecks : IO ()
pixelChecks = do
  rgba <- surfaceFormatCode (Packed RGBA32)
  rgb565 <- surfaceFormatCode RGB565
  details <- expect !(getPixelFormatInfo rgba)
  checkTrue "RGBA32 metadata" (details.storageBytes == 4 && details.hasAlpha)
  color <- expect !(mapPixelRGBA rgb565 (MkColor 255 0 0 255))
  decoded <- expect !(unmapPixelRGBA rgb565 color)
  checkTrue "RGB565 primary color" (decoded == MkColor 255 0 0 255)
  expect !(withBytes 4 $ \src => withBytes 2 $ \dst => do
    expect !(writeByte src FZ 255)
    expect !(writeByte src (FS (FS (FS FZ))) 255)
    expectFailure !(convertPixelBuffer (MkSize 1 1) rgba src 3 rgb565 dst 2)
    expectFailure !(convertPixelBuffer (MkSize 1 2) rgba src 4 rgb565 dst 2)
    expectFailure !(convertPixelBuffer (MkSize 1 1) rgba src 4 rgba src 4)
    expect !(convertPixelBuffer (MkSize 1 1) rgba src 4 rgb565 dst 2)
    withSurfaceFromPixels (MkSize 1 1) RGB565 dst 2 $ \surface => do
      red <- expect !(readSurfacePixel surface (MkPoint 0 0))
      checkTrue "converted buffer color" (red == MkColor 255 0 0 255)
      pure (Right ()))

||| Exercises palette reference retention and index checks.
|||
paletteChecks : IO ()
paletteChecks = do
  expect !(withSurface (MkSize 2 2) Index8 $ \surface => do
    escaped <- expect !(withPalette 256 $ \palette => do
      expect !(setPaletteColor palette 1 (MkColor 255 0 0 255))
      expectFailure !(setPaletteColor palette 256 (MkColor 0 0 0 255))
      red <- expect !(getPaletteColor palette 1)
      checkTrue "palette entry" (red == MkColor 255 0 0 255)
      expect !(setSurfacePalette surface palette)
      pure (Right palette))
    expectFailure !(getPaletteColor escaped 1)
    entries <- expect !(getSurfacePaletteColors surface)
    checkTrue "retained palette" (length entries == 256)
    expect !(fillSurfacePixel surface Nothing 1)
    red <- expect !(readSurfacePixel surface (MkPoint 0 0))
    checkTrue "indexed pixel" (red == MkColor 255 0 0 255)
    pure (Right ()))
  expectFailure !(withPalette {a = ()} 0 (\_ => pure (Right ())))

||| Exercises CPU operations and nested ownership.
|||
cpuChecks : Surface -> IO (Either SDLError ())
cpuChecks surface = do
  info <- expect !(getSurfaceInfo surface)
  checkTrue "surface dimensions and pitch" (info.size == MkSize 2 2 && info.pitch >= 8)
  expect !(fillSurface surface Nothing (MkColor 0 0 0 255))
  expect !(writeSurfacePixel surface (MkPoint 0 0) (MkColor 255 0 0 255))
  expectFailure !(writeSurfacePixel surface (MkPoint 2 0) (MkColor 0 0 0 255))
  expectFailure !(readSurfacePixel surface (MkPoint (-1) 0))
  red <- expect !(readSurfacePixel surface (MkPoint 0 0))
  checkTrue "pixel red" (red == MkColor 255 0 0 255)
  expect !(withBytes 16 $ \bytes => do
    expectFailure !(readSurfacePixels surface bytes 7)
    expectFailure !(readSurfacePixels surface bytes 12)
    expect !(readSurfacePixels surface bytes 8)
    first <- expect !(readByte bytes FZ)
    checkTrue "RGBA bytes" (first == 255)
    expect !(writeByte bytes FZ 0)
    expect !(writeByte bytes (FS FZ) 255)
    writeSurfacePixels surface bytes 8)
  green <- expect !(readSurfacePixel surface (MkPoint 0 0))
  checkTrue "bulk upload changed pixel" (green == MkColor 0 255 0 255)
  escaped <- expect !(withDuplicateSurface surface $ \copy => do
    expect !(flipSurface copy FlipHorizontal)
    flipped <- expect !(readSurfacePixel copy (MkPoint 1 0))
    checkTrue "horizontal flip" (flipped == MkColor 0 255 0 255)
    pure (Right copy))
  expectFailure !(getSurfaceInfo escaped)
  expect !(withConvertedSurface surface RGB565 $ \copy => do
    converted <- expect !(readSurfacePixel copy (MkPoint 0 0))
    checkTrue "surface conversion" (converted == green)
    pure (Right ()))
  expect !(withScaledSurface surface (MkSize 4 4) Nearest $ \copy => do
    scaled <- expect !(getSurfaceInfo copy)
    checkTrue "surface scaled dimensions" (scaled.size == MkSize 4 4)
    pure (Right ()))
  expect !(setSurfaceBlendMode surface BlendNone)
  expect !(withSurface (MkSize 4 4) (Packed RGBA32) $ \dst => do
    expect !(fillSurface dst Nothing (MkColor 0 0 0 255))
    expect !(blitSurface surface Nothing dst (MkPoint 1 1))
    copied <- expect !(readSurfacePixel dst (MkPoint 1 1))
    checkTrue "blit destination color" (copied == green)
    intersects <- expect !(setSurfaceClipRect dst (Just (MkRect 20 20 1 1)))
    checkTrue "empty clip is not error" (not intersects)
    _ <- expect !(setSurfaceClipRect dst Nothing)
    expect !(blitSurfaceScaled surface Nothing dst Nothing Nearest)
    scaled <- expect !(readSurfacePixel dst (MkPoint 0 0))
    checkTrue "scaled blit" (scaled == green)
    pure (Right ()))
  expectFailure !(blitSurface surface Nothing surface (MkPoint 0 0))
  key <- expect !(mapSurfaceRGBA surface green)
  expect !(setSurfaceColorKey surface (Just key))
  actual <- expect !(getSurfaceColorKey surface)
  checkTrue "surface color key" (actual == Just key)
  expect !(setSurfaceColorKey surface Nothing)
  disabled <- expect !(getSurfaceColorKey surface)
  checkTrue "disabled color key" (disabled == Nothing)
  expectFailure !shutdown
  pure (Right ())

||| Copies a CPU surface to a texture and reads back the rendered result.
|||
rendererSurfaceChecks : IO ()
rendererSurfaceChecks = do
  let config = MkWindowConfig "SDL3 Phase 2C" (MkSize 32 32) [Hidden]
  expect !(withWindow config $ \window => withRenderer window (Named "software") $ \renderer =>
    withSurface (MkSize 2 2) (Packed RGBA32) $ \source => do
      expect !(fillSurface source Nothing (MkColor 255 0 0 255))
      texture <- expect !(withTextureFromSurface renderer source $ \texture => do
        _ <- expect !(getTexturePixelFormat texture)
        expect !(setTextureBlendMode texture BlendNone)
        expect !(renderTexture renderer texture Nothing Nothing)
        readback <- expect !(withRenderReadback renderer (Just (MkRect 0 0 2 2)) $ \surface => do
          meta <- expect !(getSurfaceInfo surface)
          checkTrue "readback size" (meta.size == MkSize 2 2)
          pixel <- expect !(readSurfacePixel surface (MkPoint 0 0))
          checkTrue "rendered surface color" (pixel == MkColor 255 0 0 255)
          pure (Right surface))
        expectFailure !(readSurfacePixel readback (MkPoint 0 0))
        pure (Right texture))
      expectFailure !(getTexturePixelFormat texture)
      pure (Right ()))

||| Executes surface and pixel integration tests.
|||
export
surfaceChecks : IO ()
surfaceChecks = do
  pixelChecks
  paletteChecks
  escaped <- expect !(withSurface (MkSize 2 2) (Packed RGBA32) $ \surface => do
    expect !(cpuChecks surface)
    pure (Right surface))
  expectFailure !(getSurfaceInfo escaped)
  expectFailure !(withSurface {a = ()} (MkSize 0 1) (Packed RGBA32) (\_ => pure (Right ())))
  expectFailure !(withSurface {a = ()} (MkSize 1 1) (Packed RGBA32)
                   (\_ => pure (Left (MkSDLError "test" "intentional surface failure"))))
  rendererSurfaceChecks
