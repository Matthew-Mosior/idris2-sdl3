module Main

import Data.Fin
import SDL3
import System
import System.Directory

%default covering

||| Sequences an SDL result without throwing inside an active scope.
|||
next : IO (Either SDLError a) -> (a -> IO (Either SDLError result)) -> IO (Either SDLError result)
next operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Waits for one completion with a bounded number of early wakes.
|||
await : Nat -> AsyncQueue -> (AsyncCompletion -> IO (Either SDLError a)) -> IO (Either SDLError a)
await Z _ _ = pure (Left (MkSDLError "async example" "Timed out"))
await (S n) queue action = next (waitAsyncIO queue 1000 action) $ \result =>
  case result of
    Nothing => await n queue action
    Just value => pure (Right value)

||| Demonstrates a bounded native write, ordered close and scoped read.
|||
roundTrip : String -> IO (Either SDLError ())
roundTrip path = withAsyncQueue (MkAsyncQueueLimits 4 16 2) $ \queue =>
  next (openAsyncFile queue AsyncWriteFile path) $ \file =>
    next (withBytes 2 $ \buffer =>
      next (writeByte buffer FZ 42) $ \_ =>
        next (writeByte buffer (FS FZ) 17) $ \_ =>
          submitAsyncWrite file 0 buffer (fullIORange 2)) $ \request =>
      next (submitAsyncClose file True) $ \close =>
        next (await 10 queue (pure . Right . asyncOutcome)) $ \first =>
          next (await 10 queue (pure . Right . asyncOutcome)) $ \second =>
            if first.taskResult /= AsyncComplete || second.taskResult /= AsyncComplete ||
               not (elem request [first.requestID, second.requestID] && elem close [first.requestID, second.requestID])
               then pure (Left (MkSDLError "async example" "Write or close failed"))
               else next (openAsyncFile queue AsyncReadFile path) $ \reader =>
                 next (submitAsyncReadAll reader 2) $ \_ =>
                   await 10 queue $ \completion =>
                     withBytes 2 $ \buffer =>
                       next (copyAsyncRead completion 0 buffer (fullIORange 2)) $ \_ =>
                         next (readByte buffer FZ) $ \value =>
                           next (readByte buffer (FS FZ)) $ \other => do
                             putStrLn ("Read asynchronously: " ++ show value ++ ", " ++ show other)
                             pure (Right ())

||| Runs without a video or audio device and removes the isolated fixture.
|||
main : IO ()
main = do
  Right () <- prepareMain | Left err => die (show err)
  pid <- getPID
  stamp <- time
  let root = "sdl3-async-example-" ++ show pid ++ "-" ++ show stamp
  Right () <- createDir root | Left err => die (show err)
  let path = root ++ "/example.bin"
  result <- roundTrip path
  _ <- removePath path
  _ <- removePath root
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (Right (), Left err) => die (show err)
    (Right (), Right ()) => pure ()
