module Main

import SDL3
import Data.Nat
import System

%default covering

||| Waits for the stream queue to be consumed, with a bounded timeout.
|||
waitForAudio : Nat -> AudioStream -> IO (Either SDLError ())
waitForAudio Z _ = pure (Left (MkSDLError "playback" "Playback timed out"))
waitForAudio (S n) stream = do
  queued <- getAudioStreamQueued stream
  case queued of
    Left err => pure (Left err)
    Right 0 => do
      delay 100
      pure (Right ())
    Right _ => do
      delay 10
      waitForAudio n stream

||| Plays a WAV file through SDL's default output device.
|||
play : String -> IO (Either SDLError ())
play path = withWAV path $ \wav => do
  info <- getWAVInfo wav
  case info of
    Left err => pure (Left err)
    Right (spec, len) => withAudioDeviceStream DefaultPlayback spec $ \stream => do
      queued <- putWAVData stream wav
      case queued of
        Left err => pure (Left err)
        Right () => do
          flushed <- flushAudioStream stream
          case flushed of
            Left err => pure (Left err)
            Right () => do
              started <- resumeAudioStreamDevice stream
              case started of
                Left err => pure (Left err)
                Right () => do
                  frame <- audioFrameBytes spec
                  case frame of
                    Left err => pure (Left err)
                    Right bytes => waitForAudio (1000 + div (100 * len) (bytes * spec.frequency)) stream

||| Reads a WAV path from the command line and plays it.
|||
main : IO ()
main = do
  case !prepareMain of
    Left err => die (show err)
    Right () => do
      args <- getArgs
      case args of
        _ :: path :: _ => do
          case !(play path) of
            Left err => die (show err)
            Right () => pure ()
        _ => putStrLn "Usage: sdl3-audio-example <file.wav>"
