module SDL3.Serialization

import SDL3.Error
import SDL3.Memory
import SDL3.Raw
import public SDL3.IOStream

%default total

||| Explicit serialized byte order, independent of host endianness.
|||
public export
data IOByteOrder = IOLittleEndian | IOBigEndian

||| Maps a byte order to the native shim selector.
|||
orderTag : IOByteOrder -> Bits32
orderTag IOLittleEndian = 0
orderTag IOBigEndian = 1

||| Captures a scalar I/O failure, including EOF and not-ready status.
|||
scalarError : String -> IOStream access -> IO (Either SDLError a)
scalarError op stream = do
  err <- failure op
  status <- getIOStatus stream
  case status of
    Left _ => pure (Left err)
    Right stat => pure (Left (MkSDLError op (show stat ++
      if err.message == "" then "" else ": " ++ err.message)))

||| Reads one unsigned scalar into a separate native result slot.
||| All bit patterns are valid, so no value is used as an error sentinel.
|||
readScalar : String -> Bits32 -> IOByteOrder -> IOStream access -> IO (Either SDLError Bits64)
readScalar op width order stream =
  unsafeWithIOStreamPtr op stream $ \ptr =>
    withBytes 8 $ \result =>
      unsafeWithBufferPtr op result $ \out => do
        clearError
        ok <- primIO (prim__ioReadScalar ptr width (orderTag order) out)
        if ok == 0 then scalarError op stream
          else Right <$> primIO (prim__ioScalarValue out)

||| Writes a single unsigned scalar using SDL's endian-aware helpers.
|||
writeScalar : String -> Bits32 -> IOByteOrder -> IOStream access -> Bits64 -> IO (Either SDLError ())
writeScalar op width order stream value =
  unsafeWithIOStreamPtr op stream $ \ptr => do
    clearError
    ok <- primIO (prim__ioWriteScalar ptr width (orderTag order) value)
    if ok == 0 then scalarError op stream else pure (Right ())

||| Reads a 8-bit unsigned integer.
|||
export
readU8IO : {auto 0 readable : IOReadable access} -> IOStream access -> IO (Either SDLError Bits8)
readU8IO stream = map (map cast) (readScalar "SDL_ReadU8" 1 IOLittleEndian stream)

||| Writes a 8-bit unsigned integer.
|||
export
writeU8IO : {auto 0 writable : IOWritable access} -> IOStream access -> Bits8 -> IO (Either SDLError ())
writeU8IO stream value =
  writeScalar "SDL_WriteU8" 1 IOLittleEndian stream (cast value)

||| Reads a 8-bit signed integer.
|||
export
readS8IO : {auto 0 readable : IOReadable access} -> IOStream access -> IO (Either SDLError Int8)
readS8IO stream = map (map cast) (readScalar "SDL_ReadS8" 1 IOLittleEndian stream)

||| Writes a 8-bit signed integer.
|||
export
writeS8IO : {auto 0 writable : IOWritable access} -> IOStream access -> Int8 -> IO (Either SDLError ())
writeS8IO stream value =
  writeScalar "SDL_WriteS8" 1 IOLittleEndian stream (cast value)

||| Reads a 16-bit unsigned integer in the specified byte order.
|||
export
readU16IO : {auto 0 readable : IOReadable access} -> IOByteOrder -> IOStream access -> IO (Either SDLError Bits16)
readU16IO order stream = map (map cast) (readScalar "SDL_ReadU16" 2 order stream)

||| Writes a 16-bit unsigned integer in the specified byte order.
|||
export
writeU16IO : {auto 0 writable : IOWritable access} -> IOByteOrder -> IOStream access -> Bits16 -> IO (Either SDLError ())
writeU16IO order stream value =
  writeScalar "SDL_WriteU16" 2 order stream (cast value)

||| Reads a 16-bit signed integer in the specified byte order.
|||
export
readS16IO : {auto 0 readable : IOReadable access} -> IOByteOrder -> IOStream access -> IO (Either SDLError Int16)
readS16IO order stream = map (map cast) (readScalar "SDL_ReadS16" 2 order stream)

||| Writes a 16-bit signed integer in the specified byte order.
|||
export
writeS16IO : {auto 0 writable : IOWritable access} -> IOByteOrder -> IOStream access -> Int16 -> IO (Either SDLError ())
writeS16IO order stream value =
  writeScalar "SDL_WriteS16" 2 order stream (cast value)

||| Reads a 32-bit unsigned integer in the specified byte order.
|||
export
readU32IO : {auto 0 readable : IOReadable access} -> IOByteOrder -> IOStream access -> IO (Either SDLError Bits32)
readU32IO order stream = map (map cast) (readScalar "SDL_ReadU32" 4 order stream)

||| Writes a 32-bit unsigned integer in the specified byte order.
|||
export
writeU32IO : {auto 0 writable : IOWritable access} -> IOByteOrder -> IOStream access -> Bits32 -> IO (Either SDLError ())
writeU32IO order stream value =
  writeScalar "SDL_WriteU32" 4 order stream (cast value)

||| Reads a 32-bit signed integer in the specified byte order.
|||
export
readS32IO : {auto 0 readable : IOReadable access} -> IOByteOrder -> IOStream access -> IO (Either SDLError Int32)
readS32IO order stream = map (map cast) (readScalar "SDL_ReadS32" 4 order stream)

||| Writes a 32-bit signed integer in the specified byte order.
|||
export
writeS32IO : {auto 0 writable : IOWritable access} -> IOByteOrder -> IOStream access -> Int32 -> IO (Either SDLError ())
writeS32IO order stream value =
  writeScalar "SDL_WriteS32" 4 order stream (cast value)

||| Reads a 64-bit unsigned integer in the specified byte order.
|||
export
readU64IO : {auto 0 readable : IOReadable access} -> IOByteOrder -> IOStream access -> IO (Either SDLError Bits64)
readU64IO order stream = map (map cast) (readScalar "SDL_ReadU64" 8 order stream)

||| Writes a 64-bit unsigned integer in the specified byte order.
|||
export
writeU64IO : {auto 0 writable : IOWritable access} -> IOByteOrder -> IOStream access -> Bits64 -> IO (Either SDLError ())
writeU64IO order stream value =
  writeScalar "SDL_WriteU64" 8 order stream (cast value)

||| Reads a 64-bit signed integer in the specified byte order.
|||
export
readS64IO : {auto 0 readable : IOReadable access} -> IOByteOrder -> IOStream access -> IO (Either SDLError Int64)
readS64IO order stream = map (map cast) (readScalar "SDL_ReadS64" 8 order stream)

||| Writes a 64-bit signed integer in the specified byte order.
|||
export
writeS64IO : {auto 0 writable : IOWritable access} -> IOByteOrder -> IOStream access -> Int64 -> IO (Either SDLError ())
writeS64IO order stream value =
  writeScalar "SDL_WriteS64" 8 order stream (cast value)
