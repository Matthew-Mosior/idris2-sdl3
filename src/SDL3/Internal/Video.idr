module SDL3.Internal.Video

import SDL3.App
import SDL3.Error
import SDL3.Init
import SDL3.Raw
import SDL3.Internal.Memory
import SDL3.Video.Types

%default total

||| Runs a query on the main thread while SDL video is initialized.
|||
export
withVideoCheck :
     String
  -> IO (Either SDLError a)
  -> IO (Either SDLError a)
withVideoCheck op action = do
  main <- requireMainThread op
  case main of
    Left err => pure (Left err)
    Right () => do
      flags <- initialized [SDL3.Init.Video]
      if flags == 0
         then pure (Left (MkSDLError op "SDL video is not initialized"))
         else action

||| Converts a nonzero identifier or captures the current SDL error.
|||
export
checkedId : String -> (Bits32 -> a) -> PrimIO Bits32 -> IO (Either SDLError a)
checkedId op wrap action = do
  clearError
  value <- primIO action
  if value == 0 then Left <$> failure op else pure (Right (wrap value))

||| Copies an owned string returned by the native shim.
|||
export
checkedString : String -> PrimIO (Ptr String) -> IO (Either SDLError String)
checkedString op action = do
  clearError
  ptr <- primIO action
  result <- takeString ptr
  case result of
    Nothing => Left <$> failure op
    Just value => pure (Right value)

||| Decodes an owned native snapshot and releases its allocation.
||| Only use with synchronous internal decoders that do not retain pointers.
|||
export
withSnapshot :
     String
  -> PrimIO AnyPtr
  -> (AnyPtr -> IO a)
  -> IO (Either SDLError a)
withSnapshot op acquire decode = do
  clearError
  ptr <- primIO acquire
  null <- primIO (prim__isNull ptr)
  if null /= 0
     then Left <$> failure op
     else do
       value <- decode ptr
       primIO (prim__free ptr)
       pure (Right value)

||| Decodes two signed integer fields from a native snapshot.
|||
export
readPair : AnyPtr -> IO (Int32, Int32)
readPair ptr = do
  a <- primIO (prim__snapshotInt ptr 0)
  b <- primIO (prim__snapshotInt ptr 1)
  pure (cast a, cast b)

||| Decodes a size snapshot.
|||
export
readSize : AnyPtr -> IO Size
readSize ptr = do
  (w, h) <- readPair ptr
  pure (MkSize w h)

||| Decodes a point snapshot.
|||
export
readPoint : AnyPtr -> IO Point
readPoint ptr = do
  (x, y) <- readPair ptr
  pure (MkPoint x y)

||| Decodes a rectangle snapshot.
|||
export
readRect : AnyPtr -> IO Rect
readRect ptr = do
  (x, y) <- readPair ptr
  w <- primIO (prim__snapshotInt ptr 2)
  h <- primIO (prim__snapshotInt ptr 3)
  pure (MkRect x y (cast w) (cast h))

||| Copies an array in index order using an explicitly bounded traversal.
|||
export
collect : Nat -> Bits32 -> (Bits32 -> IO a) -> IO (List a)
collect Z _ _ = pure []
collect (S n) index read = do
  value <- read index
  rest <- collect n (index + 1) read
  pure (value :: rest)

||| Stops an indexed traversal at the first returned error.
|||
export
collectChecked :
     Nat
  -> Bits32
  -> (Bits32 -> IO (Either SDLError a))
  -> IO (Either SDLError (List a))
collectChecked Z _ _ = pure (Right [])
collectChecked (S n) index read = do
  result <- read index
  case result of
    Left err => pure (Left err)
    Right value => do
      rest <- collectChecked n (index + 1) read
      pure (map (value ::) rest)

||| Decodes a positive floating-point quantity, with zero indicating failure.
|||
export
positiveDouble : String -> PrimIO Double -> IO (Either SDLError Double)
positiveDouble op action = do
  clearError
  value <- primIO action
  if value > 0 then pure (Right value) else Left <$> failure op

||| Copies the public fields of a native mode without retaining its internal pointer.
||| The pointer must be live and non-null on the main thread.
|||
export
decodeMode : AnyPtr -> IO DisplayMode
decodeMode ptr = do
  display <- primIO (prim__modeDisplay ptr)
  format <- primIO (prim__modeFormat ptr)
  w <- primIO (prim__modeWidth ptr)
  h <- primIO (prim__modeHeight ptr)
  density <- primIO (prim__modeDensity ptr)
  refresh <- primIO (prim__modeRefresh ptr)
  num <- primIO (prim__modeRefreshNumerator ptr)
  den <- primIO (prim__modeRefreshDenominator ptr)
  pure (MkDisplayMode (MkDisplayID display) format (MkSize (cast w) (cast h))
                      density refresh (cast num) (cast den))
