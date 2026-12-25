module SDL3.IOStream

import Data.IORef
import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Memory
import SDL3.Raw

%default total

||| Static stream access permissions.
|||
public export
data IOAccess = IOReadAccess | IOWriteAccess | IOReadWriteAccess

||| Evidence that a stream supports reading.
|||
public export
data IOReadable : IOAccess -> Type where
  ReadOnlyReadable : IOReadable IOReadAccess
  ReadWriteReadable : IOReadable IOReadWriteAccess

||| Evidence that a stream supports writing.
|||
public export
data IOWritable : IOAccess -> Type where
  WriteOnlyWritable : IOWritable IOWriteAccess
  ReadWriteWritable : IOWritable IOReadWriteAccess

||| Binary file open modes with their access permissions.
||| The truncate and append modes create a file when it does not exist.
|||
public export
data IOFileMode : IOAccess -> Type where
  IOReadFile : IOFileMode IOReadAccess
  IOWriteFile : IOFileMode IOWriteAccess
  IOAppendFile : IOFileMode IOWriteAccess
  IOUpdateFile : IOFileMode IOReadWriteAccess
  IOTruncateFile : IOFileMode IOReadWriteAccess
  IOAppendUpdateFile : IOFileMode IOReadWriteAccess

||| Seek origin, with signed offsets relative to the selected position.
|||
public export
data IOSeekOrigin = IOSeekStart | IOSeekCurrent | IOSeekEnd

||| SDL stream status, independently of the number of transferred bytes.
|||
public export
data IOStatus = IOReady | IOFailed | IOEndOfFile | IONotReady
              | IOReadOnlyStatus | IOWriteOnlyStatus | IOUnknownStatus

public export
Eq IOStatus where
  IOReady == IOReady = True
  IOFailed == IOFailed = True
  IOEndOfFile == IOEndOfFile = True
  IONotReady == IONotReady = True
  IOReadOnlyStatus == IOReadOnlyStatus = True
  IOWriteOnlyStatus == IOWriteOnlyStatus = True
  IOUnknownStatus == IOUnknownStatus = True
  _ == _ = False

public export
Show IOStatus where
  show IOReady = "ready"
  show IOFailed = "I/O error"
  show IOEndOfFile = "end of file"
  show IONotReady = "not ready"
  show IOReadOnlyStatus = "read-only"
  show IOWriteOnlyStatus = "write-only"
  show IOUnknownStatus = "unknown stream status"

||| A byte subrange of a caller-owned buffer.
|||
public export
record IOByteRange where
  constructor MkIOByteRange
  offset : Nat
  length : Nat

||| Result of a read or write, including partial transfers.
||| Diagnostic text is captured only for an unsuccessful nonempty transfer.
|||
public export
record IOTransfer where
  constructor MkIOTransfer
  transferred : Nat
  status : IOStatus
  diagnostic : Maybe String

||| A scoped stream and optional borrowed backing-buffer identity.
|||
export
data IOStream : IOAccess -> Type where
  MkIOStream : Resource AnyPtr -> Maybe AnyPtr -> IOStream access

||| Constructs the full range of a capacity-indexed buffer.
|||
public export
fullIORange : Nat -> IOByteRange
fullIORange n = MkIOByteRange 0 n

||| Validates range and offset arithmetic without native integer truncation.
||| A zero-byte operation at the end of a buffer is permitted.
|||
export
validIORange : Nat -> IOByteRange -> Bool
validIORange capacity range =
  capacity <= 18446744073709551615 &&
  range.offset + range.length <= capacity

||| Tests representability as a native signed stream offset.
|||
export
validIOOffset : Integer -> Bool
validIOOffset offset = offset >= (-9223372036854775808) && offset <= 9223372036854775807

||| Returns a managed validation failure.
|||
invalid : String -> String -> IO (Either SDLError a)
invalid op message = pure (Left (MkSDLError op message))

||| Sequences returned errors without escaping active resource scopes.
|||
thenResult : IO (Either SDLError a) -> (a -> IO (Either SDLError b)) -> IO (Either SDLError b)
thenResult operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Preserves a callback error while also reporting any close failure.
|||
combineClose : Either SDLError a -> Either SDLError () -> Either SDLError a
combineClose result (Right ()) = result
combineClose (Right _) (Left err) = Left err
combineClose (Left err) (Left closeErr) =
  Left (MkSDLError err.operation (err.message ++ " (close: " ++ show closeErr ++ ")"))

||| Owns a stream across a callback and reports a failed native close.
||| The resource slot is invalidated before SDL_CloseIO runs.
|||
withStream : IO (Either SDLError AnyPtr) -> Maybe AnyPtr ->
             (IOStream access -> IO (Either SDLError a)) -> IO (Either SDLError a)
withStream acquire backing action = do
  closed <- newIORef (Right ())
  result <- withResource acquire
    (\p => do
      outcome <- check "SDL_CloseIO" (prim__ioClose p)
      writeIORef closed outcome)
    (\resource => action (MkIOStream resource backing))
  cleanup <- readIORef closed
  pure (combineClose result cleanup)

||| Maps a typed mode to its native shim selector.
|||
modeTag : IOFileMode access -> Bits32
modeTag IOReadFile = 0
modeTag IOWriteFile = 1
modeTag IOAppendFile = 2
modeTag IOUpdateFile = 3
modeTag IOTruncateFile = 4
modeTag IOAppendUpdateFile = 5

||| Opens a binary file and closes it on either returned result.
||| Write and truncate modes overwrite existing file contents.
|||
export
withFileIOStream : String -> IOFileMode access ->
                   (IOStream access -> IO (Either SDLError a)) -> IO (Either SDLError a)
withFileIOStream path mode action =
  if path == "" || elem '\0' (unpack path)
    then invalid "SDL_IOFromFile" "Expected a nonempty path without NUL bytes"
    else withStream (openNative "SDL_IOFromFile" (prim__ioFromFile path (modeTag mode))) Nothing action

||| Borrows a fixed-size mutable buffer for simultaneous read and write access.
||| The stream never frees the byte buffer, and must close before it expires.
|||
export
withMemoryIOStream : {n : Nat} -> ByteBuffer n ->
                     (IOStream IOReadWriteAccess -> IO (Either SDLError a)) -> IO (Either SDLError a)
withMemoryIOStream bytes action =
  if n == 0 || n > 9223372036854775807
    then invalid "SDL_IOFromMem" "Fixed memory stream requires a positive signed-64-bit size"
    else unsafeWithBufferPtr "SDL_IOFromMem" bytes $ \ptr =>
      withStream (openNative "SDL_IOFromMem" (prim__ioFromMemory ptr (cast n) 0)) (Just ptr) action

||| Borrows a fixed-size buffer through SDL's read-only memory stream.
||| The caller must not modify the backing bytes during this scope.
|||
export
withConstMemoryIOStream : {n : Nat} -> ByteBuffer n ->
                          (IOStream IOReadAccess -> IO (Either SDLError a)) -> IO (Either SDLError a)
withConstMemoryIOStream bytes action =
  if n == 0 || n > 9223372036854775807
    then invalid "SDL_IOFromConstMem" "Fixed memory stream requires a positive signed-64-bit size"
    else unsafeWithBufferPtr "SDL_IOFromConstMem" bytes $ \ptr =>
      withStream (openNative "SDL_IOFromConstMem" (prim__ioFromMemory ptr (cast n) 1)) (Just ptr) action

||| Opens an initially empty growable memory stream owned entirely by SDL.
||| No pointer to its potentially moving storage is exposed.
|||
export
withDynamicIOStream : (IOStream IOReadWriteAccess -> IO (Either SDLError a)) -> IO (Either SDLError a)
withDynamicIOStream = withStream (openNative "SDL_IOFromDynamicMem" prim__ioFromDynamicMemory) Nothing

||| Unsafe synchronous native bridge. Never close, retain or transfer the pointer.
|||
export
unsafeWithIOStreamPtr : String -> IOStream access -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithIOStreamPtr op (MkIOStream resource _) action = useResource op resource action

||| Maps a normalized native status code to the managed selector.
|||
statusFromTag : Bits32 -> IOStatus
statusFromTag 0 = IOReady
statusFromTag 1 = IOFailed
statusFromTag 2 = IOEndOfFile
statusFromTag 3 = IONotReady
statusFromTag 4 = IOReadOnlyStatus
statusFromTag 5 = IOWriteOnlyStatus
statusFromTag _ = IOUnknownStatus

||| Reads the latest status without performing a transfer.
|||
export
getIOStatus : IOStream access -> IO (Either SDLError IOStatus)
getIOStatus stream = unsafeWithIOStreamPtr "SDL_GetIOStatus" stream $ \p =>
  Right . statusFromTag <$> primIO (prim__ioStatus p)

||| Queries stream size, which may be unsupported by some streams.
|||
export
getIOSize : IOStream access -> IO (Either SDLError Nat)
getIOSize stream = unsafeWithIOStreamPtr "SDL_GetIOSize" stream $ \p =>
  checkedCount "SDL_GetIOSize" (prim__ioSize p)

||| Returns the actual byte position.
|||
export
tellIO : IOStream access -> IO (Either SDLError Nat)
tellIO stream = unsafeWithIOStreamPtr "SDL_TellIO" stream $ \p =>
  checkedCount "SDL_TellIO" (prim__ioTell p)

||| Converts a seek origin into the shim selector.
|||
seekTag : IOSeekOrigin -> Bits32
seekTag IOSeekStart = 0
seekTag IOSeekCurrent = 1
seekTag IOSeekEnd = 2

||| Seeks with checked signed arithmetic, returning the actual resulting position.
||| Fixed memory streams may clamp a seek to their valid range.
|||
export
seekIO : IOStream access -> IOSeekOrigin -> Integer -> IO (Either SDLError Nat)
seekIO stream origin offset =
  if not (validIOOffset offset) then invalid "SDL_SeekIO" "Offset exceeds Sint64"
    else unsafeWithIOStreamPtr "SDL_SeekIO" stream $ \p =>
      checkedCount "SDL_SeekIO" (prim__ioSeek p (cast offset) (seekTag origin))

||| Flushes pending output of a live writable stream.
|||
export
flushIO : {auto 0 writable : IOWritable access} -> IOStream access -> IO (Either SDLError ())
flushIO stream = unsafeWithIOStreamPtr "SDL_FlushIO" stream $ \p =>
  check "SDL_FlushIO" (prim__ioFlush p)

||| Returns whether a transfer buffer aliases the borrowed stream backing.
|||
aliases : Maybe AnyPtr -> AnyPtr -> IO Bool
aliases Nothing _ = pure False
aliases (Just backing) ptr = (/= 0) <$> primIO (prim__ioSameMemory backing ptr)

||| Selects either direction of the native bounded transfer.
|||
transfer : {n : Nat} -> String ->
           (AnyPtr -> AnyPtr -> Bits64 -> Bits64 -> Bits64 -> PrimIO Bits64) ->
           IOStream access -> ByteBuffer n -> IOByteRange -> IO (Either SDLError IOTransfer)
transfer op native (MkIOStream resource backing) bytes range =
  if not (validIORange n range) then invalid op "Invalid buffer byte range"
    else useResource op resource $ \stream =>
      unsafeWithBufferPtr op bytes $ \ptr => do
        aliasing <- aliases backing ptr
        if aliasing && range.length /= 0
          then invalid op "Transfer buffer aliases memory stream backing"
          else do
            -- SDL does not change status on an empty transfer.
            if range.length /= 0 then clearError else pure ()
            count <- primIO (native stream ptr (cast n) (cast range.offset) (cast range.length))
            stat <- statusFromTag <$> primIO (prim__ioStatus stream)
            if cast count > range.length then invalid op "Native transfer exceeded requested size"
              else do
                diagnostic <- if range.length /= 0 && stat /= IOReady && stat /= IOEndOfFile
                  then Just <$> getError else pure Nothing
                pure (Right (MkIOTransfer (cast count) stat diagnostic))

||| Reads at most the specified bytes into a bounded buffer range.
||| Partial reads, EOF and native errors are represented in the transfer result.
|||
export
readIO : {n : Nat} -> {auto 0 readable : IOReadable access} ->
         IOStream access -> ByteBuffer n -> IOByteRange -> IO (Either SDLError IOTransfer)
readIO = transfer "SDL_ReadIO" prim__ioRead

||| Writes at most the specified bytes from a bounded buffer range.
||| Partial writes and native errors are represented in the transfer result.
|||
export
writeIO : {n : Nat} -> {auto 0 writable : IOWritable access} ->
          IOStream access -> ByteBuffer n -> IOByteRange -> IO (Either SDLError IOTransfer)
writeIO = transfer "SDL_WriteIO" prim__ioWrite

||| Requires exactly the requested count and no transfer error.
||| No retry or rollback is performed on a short transfer.
|||
exact : String -> Nat -> IOTransfer -> IO (Either SDLError ())
exact op count result =
  if count == 0 || (result.transferred == count &&
      (result.status == IOReady || result.status == IOEndOfFile))
    then pure (Right ())
    else invalid op ("Transferred " ++ show result.transferred ++ " of " ++ show count ++
      " bytes (" ++ show result.status ++ ")" ++
      maybe "" (\message => if message == "" then "" else ": " ++ message) result.diagnostic)

||| Requires the full requested read in one SDL_ReadIO call.
||| A short read may have modified a prefix of the destination buffer.
|||
export
readExactIO : {n : Nat} -> {auto 0 readable : IOReadable access} ->
              IOStream access -> ByteBuffer n -> IOByteRange -> IO (Either SDLError ())
readExactIO stream bytes range =
  thenResult (readIO stream bytes range) (exact "SDL_ReadIO" range.length)

||| Requires the full requested write in one SDL_WriteIO call.
||| A short write may already have committed a prefix of the source.
|||
export
writeExactIO : {n : Nat} -> {auto 0 writable : IOWritable access} ->
               IOStream access -> ByteBuffer n -> IOByteRange -> IO (Either SDLError ())
writeExactIO stream bytes range =
  thenResult (writeIO stream bytes range) (exact "SDL_WriteIO" range.length)

||| Reads the remaining bytes of a known-size stream into a scoped buffer.
||| The caller supplies an allocation limit. Reading advances the position.
|||
export
withRemainingIO : {auto 0 readable : IOReadable access} -> IOStream access -> Nat ->
                  ((n : Nat) -> ByteBuffer n -> IO (Either SDLError a)) -> IO (Either SDLError a)
withRemainingIO stream limit action =
  thenResult (getIOSize stream) $ \size =>
    thenResult (tellIO stream) $ \position =>
      if position > size then invalid "IO remaining bytes" "Position exceeds stream size"
        else let count : Nat = cast (the Integer (cast size) - the Integer (cast position)) in
          if count > limit then invalid "IO remaining bytes" "Stream exceeds allocation limit"
            else withBytes count $ \bytes =>
              thenResult (readExactIO stream bytes (fullIORange count)) $ \_ => action count bytes

||| Opens a readable file and loads its known size subject to an allocation limit.
|||
export
withLoadedFileIO : String -> Nat -> ((n : Nat) -> ByteBuffer n -> IO (Either SDLError a)) ->
                   IO (Either SDLError a)
withLoadedFileIO path limit action =
  withFileIOStream path IOReadFile $ \stream => withRemainingIO stream limit action

||| Saves a bounded byte range to a file, truncating any previous contents.
||| The range and live source are checked before opening the file.
|||
export
saveFileIO : {n : Nat} -> String -> ByteBuffer n -> IOByteRange -> IO (Either SDLError ())
saveFileIO path bytes range =
  if not (validIORange n range) then invalid "saveFileIO" "Invalid buffer byte range"
    else unsafeWithBufferPtr "saveFileIO" bytes $ \_ =>
      withFileIOStream path IOWriteFile $ \stream => writeExactIO stream bytes range
