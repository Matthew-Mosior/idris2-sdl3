module AudioChecks

import Data.Fin
import SDL3
import System

%default covering

||| Extracts a successful result or fails the test.
|||
ok : Either SDLError a -> IO a
ok (Right x) = pure x
ok (Left err) = die (show err)

||| Requires an explicit structured error.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected audio failure"

||| Checks an audio assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: audio " ++ label)

||| Checks bounded transfers and offline format conversion.
|||
conversionChecks : IO ()
conversionChecks = do
  u8 <- audioFormat PCM_U8
  s16 <- audioFormat PCM_S16LE
  let input = MkAudioSpec u8 1 8000
  let output = MkAudioSpec s16 1 8000
  assert "frame size" (!(ok !(audioFrameBytes output)) == 2)
  bad !(audioFrameBytes (MkAudioSpec u8 0 8000))
  bad !(withAudioStream {a = ()} (MkAudioSpec u8 1 2147483648) output (\_ => pure (Right ())))
  escaped <- ok !(withAudioStream input output $ \stream => do
    formats <- ok !(getAudioStreamFormats stream)
    assert "format" (formats.source == input && formats.destination == output)
    bad !(resumeAudioStreamDevice stream)
    bad !shutdown
    ok !(withBytes 4 $ \src => withBytes 8 $ \dst => do
      ok !(writeByte src FZ 128)
      ok !(writeByte src (FS FZ) 128)
      ok !(writeByte src (FS (FS FZ)) 128)
      ok !(writeByte src (FS (FS (FS FZ))) 128)
      bad !(putAudioData stream src 5)
      bad !(getAudioData stream dst 9)
      assert "empty read" (!(ok !(getAudioData stream dst 8)) == 0)
      ok !(putAudioData stream src 4)
      assert "queued input bytes" (!(ok !(getAudioStreamQueued stream)) == 4)
      ok !(flushAudioStream stream)
      assert "available converted bytes" (!(ok !(getAudioStreamAvailable stream)) == 8)
      assert "converted read" (!(ok !(getAudioData stream dst 8)) == 8)
      assert "silence conversion" (!(ok !(readByte dst FZ)) == 0 && !(ok !(readByte dst (FS FZ))) == 0)
      assert "consumed" (!(ok !(getAudioStreamAvailable stream)) == 0)
      ok !(putAudioData stream src 4)
      ok !(clearAudioStream stream)
      assert "cleared" (!(ok !(getAudioStreamQueued stream)) == 0)
      ok !(setAudioStreamFormats stream output output)
      bad !(putAudioData stream src 1)
      pure (Right ()))
    ok !(setAudioStreamGain stream 0.5)
    assert "gain" (!(ok !(getAudioStreamGain stream)) == 0.5)
    bad !(setAudioStreamGain stream (-1))
    ok !(setAudioStreamFrequencyRatio stream 2)
    assert "ratio" (!(ok !(getAudioStreamFrequencyRatio stream)) == 2)
    bad !(setAudioStreamFrequencyRatio stream 0)
    pure (Right stream))
  bad !(getAudioStreamAvailable escaped)
  ok !(withAudioStream output (MkAudioSpec s16 2 16000) $ \stream =>
    withBytes 64 $ \src => withBytes 512 $ \dst => do
      ok !(putAudioData stream src 64)
      ok !(flushAudioStream stream)
      available <- ok !(getAudioStreamAvailable stream)
      assert "resampling and channel conversion" (available > 64 && available <= 512 && mod available 4 == 0)
      received <- ok !(getAudioData stream dst 512)
      assert "resampled read" (received == available)
      pure (Right ()))
  bad !(withAudioStream {a = ()} input output (\_ => pure (Left (MkSDLError "test" "intentional"))))

||| Loads the checked-in fixture from either the package or repository root.
|||
withFixture : (WAVData -> IO (Either SDLError a)) -> IO (Either SDLError a)
withFixture action = do
  first <- withWAV "fixtures/phase4.wav" (\wav => Right <$> action wav)
  case first of
    Left _ => withWAV "test/fixtures/phase4.wav" action
    Right result => pure result

||| Checks WAV metadata, bounds, ownership and format matching.
|||
wavChecks : IO ()
wavChecks = do
  bad !(withWAV {a = ()} "nonexistent-phase4.wav" (\_ => pure (Right ())))
  escaped <- ok !(withFixture $ \wav => do
    (spec, len) <- ok !(getWAVInfo wav)
    u8 <- audioFormat PCM_U8
    assert "WAV specification" (spec == MkAudioSpec u8 1 8000 && len == 4)
    ok !(withBytes 3 $ \small => do
      bad !(copyWAVData wav small)
      pure (Right ()))
    ok !(withBytes 4 $ \bytes => do
      ok !(copyWAVData wav bytes)
      assert "WAV PCM" (!(ok !(readByte bytes (FS FZ))) == 128)
      pure (Right ()))
    ok !(withAudioStream spec spec $ \stream => do
      ok !(putWAVData stream wav)
      assert "WAV queued" (!(ok !(getAudioStreamQueued stream)) == 4)
      pure (Right ()))
    ok !(withAudioStream ({frequency := 16000} spec) spec $ \stream => do
      bad !(putWAVData stream wav)
      pure (Right ()))
    pure (Right wav))
  bad !(getWAVInfo escaped)

||| Exercises a dummy playback device and recording stream without hardware.
|||
deviceAudioChecks : IO ()
deviceAudioChecks = do
  bad !(getAudioDevices Playback)
  drivers <- ok !getAudioDrivers
  assert "dummy driver compiled" (elem "dummy" drivers)
  ok !(setHintWithPriority "SDL_AUDIO_DRIVER" "dummy" Override)
  f <- audioFormat PCM_S16
  let spec = MkAudioSpec f 1 8000
  ok !(withSDL [SDL3.Init.Audio] $ do
    driver <- ok !getCurrentAudioDriver
    assert "dummy driver active" (driver == "dummy")
    _ <- ok !(getAudioDevices Playback)
    _ <- ok !(getAudioDevices Recording)
    escaped <- ok !(withAudioDevice DefaultPlayback $ \dev => do
      info <- ok !(getOpenedAudioDeviceInfo dev)
      assert "negotiated frequency" (info.spec.frequency > 0)
      deviceID <- ok !(getOpenedAudioDeviceID dev)
      ok !(setAudioDeviceGain dev 0.5)
      assert "device gain" (!(ok !(getAudioDeviceGain dev)) == 0.5)
      ok !(pauseAudioDevice dev)
      assert "device paused" !(ok !(audioDevicePaused dev))
      ok !(withBoundAudioStream dev spec $ \stream => do
        assert "bound device ID" (!(ok !(getAudioStreamDeviceID stream)) == deviceID)
        format <- ok !(getAudioStreamFormats stream)
        assert "bound input format" (format.source == spec)
        bad !(setAudioStreamFormats stream spec spec)
        ok !(withBytes 8 $ \bytes => putAudioData stream bytes 8)
        pure (Right ()))
      pure (Right dev))
    bad !(getOpenedAudioDeviceInfo escaped)
    stream <- ok !(withAudioDeviceStream DefaultPlayback spec $ \stream => do
      _ <- ok !(getAudioStreamDeviceInfo stream)
      assert "owned stream starts paused" !(ok !(audioStreamDevicePaused stream))
      ok !(withBytes 8 $ \bytes => putAudioData stream bytes 8)
      ok !(resumeAudioStreamDevice stream)
      assert "resumed" (not !(ok !(audioStreamDevicePaused stream)))
      ok !(pauseAudioStreamDevice stream)
      pure (Right stream))
    bad !(resumeAudioStreamDevice stream)
    ok !(withAudioDeviceStream DefaultRecording spec $ \stream => do
      formats <- ok !(getAudioStreamFormats stream)
      assert "recording output format" (formats.destination == spec)
      ok !(withBytes 8 $ \bytes => do
        count <- ok !(getAudioData stream bytes 8)
        assert "paused capture empty" (count == 0)
        pure (Right ()))
      ok !(resumeAudioStreamDevice stream)
      ok !(pauseAudioStreamDevice stream)
      pure (Right ()))
    pure (Right ()))
  assert "subsystem released" (!(initialized [SDL3.Init.Audio]) == 0)
  ok !(resetHint "SDL_AUDIO_DRIVER")

||| Runs audio tests after the input device tests.
|||
export
audioChecks : IO ()
audioChecks = do
  conversionChecks
  wavChecks
  deviceAudioChecks
