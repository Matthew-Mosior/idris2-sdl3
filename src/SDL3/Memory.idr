module SDL3.Memory

import Data.Fin
import SDL3.Raw
import SDL3.Error
import SDL3.Internal.Resource

%default total

||| An owned zero-initialized native byte buffer of exactly n logical bytes.
|||
export
data ByteBuffer : Nat -> Type where
  MkByteBuffer : Resource AnyPtr -> ByteBuffer n

||| Checks representability before allocating zeroed bytes.
|||
private
acquire : Nat -> IO (Either SDLError AnyPtr)
acquire n = do
  let size : Bits64 = cast n
  let roundTrip : Nat = cast size
  if roundTrip /= n
     then pure (Left (MkSDLError "SDL_calloc" "Size exceeds 64 bits"))
     else do
       ptr <- primIO (prim__alloc size)
       isNull <- primIO (prim__isNull ptr)
       if isNull /= 0 then Left <$> failure "SDL_calloc" else pure (Right ptr)

||| Allocates scoped bytes and releases them on either returned result.
|||
export
withBytes : (n : Nat) -> (ByteBuffer n -> IO (Either SDLError a)) -> IO (Either SDLError a)
withBytes n action = withResource (acquire n) (\p => primIO (prim__free p)) (action . MkByteBuffer)

||| Reads one byte using a statically bounded index.
|||
export
readByte : ByteBuffer n -> Fin n -> IO (Either SDLError Bits8)
readByte (MkByteBuffer resource) offset = useResource "readByte" resource $ \ptr =>
  Right <$> primIO (prim__readByte ptr (cast (finToNat offset)))

||| Writes one byte using a statically bounded index.
|||
export
writeByte : ByteBuffer n -> Fin n -> Bits8 -> IO (Either SDLError ())
writeByte (MkByteBuffer resource) offset value = useResource "writeByte" resource $ \ptr => do
  primIO (prim__writeByte ptr (cast (finToNat offset)) value)
  pure (Right ())

||| Unsafe interop bridge for synchronous native operations.
||| Never retain or free the pointer or access bytes outside the logical length.
|||
export
unsafeWithBufferPtr : String -> ByteBuffer n -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithBufferPtr op (MkByteBuffer resource) = useResource op resource
