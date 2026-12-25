module SDL3.AsyncIO

import Data.IORef
import SDL3.Error
import SDL3.Filesystem
import public SDL3.IOStream
import SDL3.Internal.Device
import SDL3.Internal.Memory
import SDL3.Internal.Resource
import SDL3.Memory
import SDL3.Raw

%default total

||| Async binary open modes. Positions are explicit, so append is not supported.
|||
public export
data AsyncFileMode : IOAccess -> Type where
  AsyncReadFile : AsyncFileMode IOReadAccess
  AsyncWriteFile : AsyncFileMode IOWriteAccess
  AsyncUpdateFile : AsyncFileMode IOReadWriteAccess
  AsyncTruncateFile : AsyncFileMode IOReadWriteAccess

||| A queue-local identifier for a submitted asynchronous operation.
|||
public export
record AsyncRequestID where
  constructor MkAsyncRequestID
  value : Bits64

public export
Eq AsyncRequestID where
  MkAsyncRequestID a == MkAsyncRequestID b = a == b

public export
Show AsyncRequestID where
  show (MkAsyncRequestID id) = show id

||| A queue-local identifier for an opened asynchronous file.
|||
public export
record AsyncFileID where
  constructor MkAsyncFileID
  value : Bits64

public export
Eq AsyncFileID where
  MkAsyncFileID a == MkAsyncFileID b = a == b

||| A completed task kind, independent of native enum representation.
|||
public export
data AsyncTaskKind = AsyncRead | AsyncWrite | AsyncClose | AsyncLoad | AsyncUnknownTask

public export
Eq AsyncTaskKind where
  AsyncRead == AsyncRead = True
  AsyncWrite == AsyncWrite = True
  AsyncClose == AsyncClose = True
  AsyncLoad == AsyncLoad = True
  AsyncUnknownTask == AsyncUnknownTask = True
  _ == _ = False

||| Completion status, distinct from submission success and queue readiness.
|||
public export
data AsyncResult = AsyncComplete | AsyncFailure | AsyncCanceled | AsyncUnknownResult

public export
Eq AsyncResult where
  AsyncComplete == AsyncComplete = True
  AsyncFailure == AsyncFailure = True
  AsyncCanceled == AsyncCanceled = True
  AsyncUnknownResult == AsyncUnknownResult = True
  _ == _ = False

||| Copied completion metadata. No native pointers escape the callback.
|||
public export
record AsyncOutcome where
  constructor MkAsyncOutcome
  requestID : AsyncRequestID
  fileID : Maybe AsyncFileID
  taskKind : AsyncTaskKind
  taskResult : AsyncResult
  fileOffset : Nat
  bytesRequested : Nat
  bytesTransferred : Nat
  diagnostic : Maybe String

||| Limits for the pending and borrowed tasks, transfer bytes and live files.
||| Native whole-file loads are explicitly excluded from the byte budget.
|||
public export
record AsyncQueueLimits where
  constructor MkAsyncQueueLimits
  taskLimit : Nat
  byteBudget : Nat
  fileLimit : Nat

||| Queue occupancy includes completions currently borrowed by a receiver.
|||
public export
record AsyncQueueStats where
  constructor MkAsyncQueueStats
  outstanding : Nat
  reservedBytes : Nat

||| An owned main-thread queue of SDL background operations.
|||
export
data AsyncQueue = MkAsyncQueue (Resource AnyPtr)

||| An access-indexed queue-owned file. Aliases share the same native ID.
|||
export
data AsyncFile : IOAccess -> Type where
  MkAsyncFile : Resource AnyPtr -> AsyncFileID -> AsyncFile access

||| A scoped completion whose native read buffer is valid only in its receiver.
|||
export
data AsyncCompletion = MkAsyncCompletion AsyncOutcome (Resource AnyPtr)

||| Reports invalid managed input.
|||
invalidAsync : String -> String -> IO (Either SDLError a)
invalidAsync op message = pure (Left (MkSDLError op message))

||| Checks representability and native range arithmetic before narrowing.
|||
export
validAsyncRange : Nat -> Nat -> Bool
validAsyncRange offset count = count > 0 && offset + count <= 18446744073709551615

||| Checks bounded queue policy before native allocation.
|||
export
validAsyncQueueLimits : AsyncQueueLimits -> Bool
validAsyncQueueLimits limits =
  limits.taskLimit > 0 && limits.taskLimit <= 1024 &&
  limits.byteBudget > 0 && limits.byteBudget <= 1073741824 &&
  limits.fileLimit > 0 && limits.fileLimit <= 256

||| Combines a returned action failure with the result of queue cleanup.
|||
combineAsync : Either SDLError a -> Either SDLError () -> Either SDLError a
combineAsync (Right value) (Right ()) = Right value
combineAsync (Right _) (Left cleanup) = Left cleanup
combineAsync (Left err) (Right ()) = Left err
combineAsync (Left err) (Left cleanup) =
  Left (MkSDLError err.operation (err.message ++ " (async cleanup: " ++ show cleanup ++ ")"))

||| Creates a scoped queue, waits for outstanding work and closes open files on exit.
||| Scope exit can block. Unobserved task failures and close failures are reported.
|||
export
withAsyncQueue : AsyncQueueLimits -> (AsyncQueue -> IO (Either SDLError a)) -> IO (Either SDLError a)
withAsyncQueue limits action =
  if not (validAsyncQueueLimits limits)
     then invalidAsync "withAsyncQueue" "Invalid queue limits"
     else do
       closed <- newIORef (Right ())
       result <- withResource
         (openNative "SDL_CreateAsyncIOQueue"
           (prim__asyncQueueCreate (cast limits.taskLimit) (cast limits.byteBudget) (cast limits.fileLimit)))
         (\ptr => do
           cleanup <- check "SDL_DestroyAsyncIOQueue" (prim__asyncQueueDestroy ptr)
           writeIORef closed cleanup)
         (action . MkAsyncQueue)
       cleanup <- readIORef closed
       pure (combineAsync result cleanup)

||| Converts a typed open mode to a stable shim tag.
|||
modeTag : AsyncFileMode access -> Bits32
modeTag AsyncReadFile = 0
modeTag AsyncWriteFile = 1
modeTag AsyncUpdateFile = 2
modeTag AsyncTruncateFile = 3

||| Converts a nonzero queue-local ID or reports an immediate submission error.
|||
checkedAsyncID : String -> (Bits64 -> a) -> PrimIO Bits64 -> IO (Either SDLError a)
checkedAsyncID op wrap action = do
  value <- primIO action
  if value == 0 then Left <$> failure op else pure (Right (wrap value))

||| Opens a queue-owned file synchronously. The native transfer tasks are asynchronous.
||| Explicit close is optional since the queue also closes remaining files at exit.
|||
export
openAsyncFile : AsyncQueue -> AsyncFileMode access -> String -> IO (Either SDLError (AsyncFile access))
openAsyncFile (MkAsyncQueue resource) mode path =
  if not (validFilesystemPath path) then invalidAsync "SDL_AsyncIOFromFile" "Invalid path"
  else useResource "SDL_AsyncIOFromFile" resource $ \ptr =>
    checkedAsyncID "SDL_AsyncIOFromFile" (MkAsyncFile resource . MkAsyncFileID)
      (prim__asyncFileOpen ptr path (modeTag mode))

||| Reads the stable queue-local file identity without accessing native storage.
|||
export
asyncFileID : AsyncFile access -> AsyncFileID
asyncFileID (MkAsyncFile _ id) = id

||| Queries the current file size synchronously. Fails after a successful close submission.
|||
export
asyncFileSize : AsyncFile access -> IO (Either SDLError Nat)
asyncFileSize (MkAsyncFile resource (MkAsyncFileID id)) = useResource "SDL_GetAsyncIOSize" resource $ \ptr =>
  checkedCount "SDL_GetAsyncIOSize" (prim__asyncFileSize ptr id)

||| Submits a nonempty explicit-offset read into native queue-owned storage.
||| A successful completion may transfer fewer bytes than requested.
|||
export
submitAsyncRead : {auto 0 readable : IOReadable access} -> AsyncFile access -> Nat -> Nat ->
                  IO (Either SDLError AsyncRequestID)
submitAsyncRead (MkAsyncFile resource (MkAsyncFileID id)) offset count =
  if not (validAsyncRange offset count) then invalidAsync "SDL_ReadAsyncIO" "Invalid read range"
  else useResource "SDL_ReadAsyncIO" resource $ \ptr =>
    checkedAsyncID "SDL_ReadAsyncIO" MkAsyncRequestID (prim__asyncSubmitRead ptr id (cast offset) (cast count))

||| Reads the current nonempty file size up to an explicit caller maximum.
||| This is not a snapshot if another actor changes the file before the read.
|||
export
submitAsyncReadAll : {auto 0 readable : IOReadable access} -> AsyncFile access -> Nat ->
                     IO (Either SDLError AsyncRequestID)
submitAsyncReadAll file maximum = do
  size <- asyncFileSize file
  case size of
    Left err => pure (Left err)
    Right n =>
      if n == 0 || n > maximum then invalidAsync "submitAsyncReadAll" "Empty file or size exceeds the maximum"
      else submitAsyncRead file 0 n

||| Copies source bytes into native storage before submitting a write.
||| The caller's source buffer may be immediately changed or released.
|||
export
submitAsyncWrite : {auto 0 writable : IOWritable access} -> {n : Nat} ->
                   AsyncFile access -> Nat -> ByteBuffer n -> IOByteRange ->
                   IO (Either SDLError AsyncRequestID)
submitAsyncWrite (MkAsyncFile resource (MkAsyncFileID id)) offset buffer range =
  if not (validIORange n range && validAsyncRange offset range.length)
     then invalidAsync "SDL_WriteAsyncIO" "Invalid write range"
     else useResource "SDL_WriteAsyncIO" resource $ \ptr =>
       unsafeWithBufferPtr "SDL_WriteAsyncIO" buffer $ \source =>
         checkedAsyncID "SDL_WriteAsyncIO" MkAsyncRequestID
           (prim__asyncSubmitWrite ptr id (cast offset) source (cast n) (cast range.offset) (cast range.length))

||| Submits a close after prior operations. The file ID is invalidated immediately on success.
||| True requests durable flushing. False is suitable for disposable data.
|||
export
submitAsyncClose : AsyncFile access -> Bool -> IO (Either SDLError AsyncRequestID)
submitAsyncClose (MkAsyncFile resource (MkAsyncFileID id)) flush =
  useResource "SDL_CloseAsyncIO" resource $ \ptr =>
    checkedAsyncID "SDL_CloseAsyncIO" MkAsyncRequestID (prim__asyncSubmitClose ptr id (if flush then 1 else 0))

||| Submits SDL's whole-file load, which allocates without a size limit.
||| Only use with trusted, bounded file sizes. This allocation bypasses the queue byte budget.
|||
export
unsafeSubmitAsyncLoadFile : AsyncQueue -> String -> IO (Either SDLError AsyncRequestID)
unsafeSubmitAsyncLoadFile (MkAsyncQueue resource) path =
  if not (validFilesystemPath path) then invalidAsync "SDL_LoadFileAsync" "Invalid path"
  else useResource "SDL_LoadFileAsync" resource $ \ptr =>
    checkedAsyncID "SDL_LoadFileAsync" MkAsyncRequestID (prim__asyncSubmitLoad ptr path)

||| Reads the queue's current occupied slots and reserved native transfer bytes.
|||
export
asyncQueueStats : AsyncQueue -> IO (Either SDLError AsyncQueueStats)
asyncQueueStats (MkAsyncQueue resource) = useResource "asyncQueueStats" resource $ \ptr => do
  count <- primIO (prim__asyncQueueCount ptr)
  bytes <- primIO (prim__asyncQueueBytes ptr)
  pure (Right (MkAsyncQueueStats (cast count) (cast bytes)))

||| Converts a stable task tag.
|||
decodeKind : Bits32 -> AsyncTaskKind
decodeKind 0 = AsyncRead
decodeKind 1 = AsyncWrite
decodeKind 2 = AsyncClose
decodeKind 3 = AsyncLoad
decodeKind _ = AsyncUnknownTask

||| Converts a stable completion result.
|||
decodeResult : Bits32 -> AsyncResult
decodeResult 0 = AsyncComplete
decodeResult 1 = AsyncFailure
decodeResult 2 = AsyncCanceled
decodeResult _ = AsyncUnknownResult

||| Copies metadata before exposing the scoped completion.
|||
decodeOutcome : AnyPtr -> IO AsyncOutcome
decodeOutcome ptr = do
  request <- primIO (prim__asyncOutcomeID ptr)
  file <- primIO (prim__asyncOutcomeFileID ptr)
  kind <- primIO (prim__asyncOutcomeKind ptr)
  result <- primIO (prim__asyncOutcomeResult ptr)
  offset <- primIO (prim__asyncOutcomeOffset ptr)
  requested <- primIO (prim__asyncOutcomeRequested ptr)
  transferred <- primIO (prim__asyncOutcomeTransferred ptr)
  diagnostic <- primIO (prim__asyncOutcomeDiagnostic ptr) >>= takeString
  pure (MkAsyncOutcome (MkAsyncRequestID request) (if file == 0 then Nothing else Just (MkAsyncFileID file))
         (decodeKind kind) (decodeResult result) (cast offset) (cast requested) (cast transferred) diagnostic)

||| Retrieves pure metadata, which remains valid even after the completion scope.
|||
export
asyncOutcome : AsyncCompletion -> AsyncOutcome
asyncOutcome (MkAsyncCompletion outcome _) = outcome

||| Copies a successful read or load completion into a caller buffer.
||| Source coordinates refer to transferred bytes, not the requested count.
|||
export
copyAsyncRead : {n : Nat} -> AsyncCompletion -> Nat -> ByteBuffer n -> IOByteRange ->
                IO (Either SDLError ())
copyAsyncRead (MkAsyncCompletion outcome resource) sourceOffset dest range =
  if not (validIORange n range && sourceOffset + range.length <= outcome.bytesTransferred)
     then invalidAsync "copyAsyncRead" "Invalid completion or destination range"
     else useResource "copyAsyncRead" resource $ \task =>
       unsafeWithBufferPtr "copyAsyncRead" dest $ \ptr =>
         check "copyAsyncRead" (prim__asyncCopyRead task (cast sourceOffset) ptr (cast n)
                                (cast range.offset) (cast range.length))

||| Receives a completion exactly once, invalidating its native buffer on receiver exit.
|||
receiveAsync : AsyncQueue -> Nat -> (AsyncCompletion -> IO (Either SDLError a)) ->
               IO (Either SDLError (Maybe a))
receiveAsync (MkAsyncQueue resource) timeout action =
  if timeout > 2147483647 then invalidAsync "SDL_WaitAsyncIOResult" "Timeout exceeds SDL Sint32"
  else useResource "SDL_GetAsyncIOResult" resource $ \queue => do
    ptr <- primIO (prim__asyncTake queue (cast timeout))
    null <- primIO (prim__isNull ptr)
    if null /= 0
       then do
         failed <- primIO (prim__asyncTakeFailed queue)
         if failed /= 0 then Left <$> failure "SDL_WaitAsyncIOResult" else pure (Right Nothing)
       else do
         outcome <- decodeOutcome ptr
         result <- withResource (pure (Right ptr))
                     (\task => primIO (prim__asyncRelease queue task))
                     (action . MkAsyncCompletion outcome)
         pure (map Just result)

||| Polls for a finished task without blocking. Nothing means no completion was obtained.
|||
export
pollAsyncIO : AsyncQueue -> (AsyncCompletion -> IO (Either SDLError a)) -> IO (Either SDLError (Maybe a))
pollAsyncIO queue = receiveAsync queue 0

||| Waits up to a bounded timeout. Nothing can indicate a timeout or an early wake.
||| Completions may arrive in an order different from submission.
|||
export
waitAsyncIO : AsyncQueue -> Nat -> (AsyncCompletion -> IO (Either SDLError a)) -> IO (Either SDLError (Maybe a))
waitAsyncIO = receiveAsync

||| Signals native waiters without canceling work. Managed queues are main-thread confined.
|||
export
signalAsyncQueue : AsyncQueue -> IO (Either SDLError ())
signalAsyncQueue (MkAsyncQueue resource) = useResource "SDL_SignalAsyncIOQueue" resource $ \ptr => do
  primIO (prim__asyncSignal ptr)
  pure (Right ())
