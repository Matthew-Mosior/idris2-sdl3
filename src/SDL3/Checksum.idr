module SDL3.Checksum

import SDL3.Error
import SDL3.Internal.Video
import SDL3.IOStream
import SDL3.Memory
import SDL3.Raw

%default total

||| Validates a logical range and reads a normalized native checksum.
|||
checksum : {n : Nat} -> String ->
           (AnyPtr -> Bits64 -> Bits64 -> Bits64 -> Bits32 -> PrimIO AnyPtr) ->
           Bits32 -> ByteBuffer n -> IOByteRange -> IO (Either SDLError Bits32)
checksum {n} op native seed buffer range =
  if not (validIORange n range) then pure (Left (MkSDLError op "Invalid checksum byte range"))
     else unsafeWithBufferPtr op buffer $ \ptr =>
       withSnapshot op (native ptr (cast n) (cast range.offset) (cast range.length) seed) $
         \snapshot => cast <$> primIO (prim__snapshotInt snapshot 0)

||| Updates a CRC-16 with a checked byte range. Use zero for a new stream.
|||
export
crc16 : {n : Nat} -> Bits16 -> ByteBuffer n -> IOByteRange -> IO (Either SDLError Bits16)
crc16 seed buffer range = map (map cast) (checksum "SDL_crc16" prim__checksumCRC16 (cast seed) buffer range)

||| Updates a CRC-32 with a checked byte range. Use zero for a new stream.
|||
export
crc32 : {n : Nat} -> Bits32 -> ByteBuffer n -> IOByteRange -> IO (Either SDLError Bits32)
crc32 = checksum "SDL_crc32" prim__checksumCRC32

||| Computes a seeded MurmurHash3 value. Unlike the CRCs it is not incremental.
||| This is a noncryptographic hash, not an authentication mechanism.
|||
export
murmur3 : {n : Nat} -> Bits32 -> ByteBuffer n -> IOByteRange -> IO (Either SDLError Bits32)
murmur3 = checksum "SDL_murmur3_32" prim__checksumMurmur3
