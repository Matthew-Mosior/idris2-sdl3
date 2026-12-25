module SDL3.Internal.Device

import Data.Vect
import SDL3.App
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Internal.Video

%default total

||| Checks the main thread and the requested initialized subsystem.
|||
export
withDeviceCheck : Subsystem -> String -> IO (Either SDLError a) -> IO (Either SDLError a)
withDeviceCheck system op action = do
  main <- requireMainThread op
  case main of
    Left err => pure (Left err)
    Right () => do
      flags <- initialized [system]
      if flags == 0 then pure (Left (MkSDLError op "SDL device subsystem is not initialized"))
         else action

||| Acquires a non-null native device pointer.
|||
export
openNative : String -> PrimIO AnyPtr -> IO (Either SDLError AnyPtr)
openNative op acquire = do
  clearError
  ptr <- primIO acquire
  null <- primIO (prim__isNull ptr)
  if null /= 0 then Left <$> failure op else pure (Right ptr)

||| Copies all identifiers from an owned, null-terminated native list.
|||
export
deviceList : String -> PrimIO AnyPtr -> (AnyPtr -> PrimIO Bits32)
          -> (AnyPtr -> Bits32 -> PrimIO Bits64) -> (Bits64 -> a)
          -> IO (Either SDLError (List a))
deviceList op acquire count at wrap = withSnapshot op acquire $ \ptr => do
  n <- primIO (count ptr)
  collect (cast n) 0 $ \index => wrap <$> primIO (at ptr index)

||| Interprets native nonnegative counts, preserving zero as a valid count.
|||
export
checkedCount : String -> PrimIO Int64 -> IO (Either SDLError Nat)
checkedCount op action = do
  clearError
  n <- primIO action
  if n < 0 then Left <$> failure op else pure (Right (cast n))

||| Reads an integer with a distinguished out-of-band native failure sentinel.
|||
export
checkedInt : String -> Int64 -> PrimIO Int64 -> IO (Either SDLError Int64)
checkedInt op sentinel action = do
  clearError
  value <- primIO action
  if value == sentinel then Left <$> failure op else pure (Right value)

||| Reads a native Boolean query.
|||
export
boolQuery : PrimIO Bits32 -> IO (Either SDLError Bool)
boolQuery action = Right . (/= 0) <$> primIO action

||| Maps an optional player index to SDL's -1 sentinel and checks range.
|||
export
playerValue : Maybe Nat -> Either SDLError Int64
playerValue Nothing = Right (-1)
playerValue (Just n) =
  if n > 2147483647 then Left (MkSDLError "player index" "Index exceeds native int")
     else Right (cast n)

||| Validates a runtime index before crossing a fixed-width FFI boundary.
|||
export
nativeIndex : String -> Nat -> (Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
nativeIndex op n action =
  if n > 2147483647 then pure (Left (MkSDLError op "Index exceeds native int"))
     else action (cast n)

||| Copies exactly n floating-point entries from a live native snapshot.
|||
export
readSamples : (n : Nat) -> Bits32 -> AnyPtr -> IO (Vect n Double)
readSamples Z _ _ = pure []
readSamples (S n) i p = do
  value <- primIO (prim__snapshotDouble p i)
  rest <- readSamples n (i + 1) p
  pure (value :: rest)
