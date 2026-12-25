module Main

import SDL3
import System

%default covering

||| Sequences a fallible operation without leaving a resource scope.
|||
andThen : {0 input, output : Type} -> IO (Either SDLError input) ->
          (input -> IO (Either SDLError output)) -> IO (Either SDLError output)
andThen operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Serializes a small binary record and reads it back from a growable stream.
|||
roundTrip : IO (Either SDLError ())
roundTrip = withDynamicIOStream $ \stream =>
  andThen (writeU16IO IOBigEndian stream 1) $ \_ =>
    andThen (writeS32IO IOLittleEndian stream (-42)) $ \_ =>
      andThen (getIOSize stream) $ \size =>
        andThen (seekIO stream IOSeekStart 0) $ \_ =>
          andThen (readU16IO IOBigEndian stream) $ \version =>
            andThen (readS32IO IOLittleEndian stream) $ \value => do
              putStrLn ("Serialized bytes: " ++ show size)
              putStrLn ("Version: " ++ show version ++ ", value: " ++ show value)
              if size == 6 && version == 1 && value == -42 then pure (Right ())
                else pure (Left (MkSDLError "stream example" "Unexpected round-trip result"))

||| Prepares SDL and runs the example without a window or device.
|||
main : IO ()
main = do
  result <- andThen prepareMain (\_ => roundTrip)
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (Right (), Left err) => die (show err)
    (Right (), Right ()) => pure ()
