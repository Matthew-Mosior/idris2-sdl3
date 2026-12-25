module SDL3.Storage

import Data.IORef
import SDL3.App
import SDL3.Error
import SDL3.Filesystem
import SDL3.Internal.Device
import SDL3.Internal.Filesystem
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Memory
import SDL3.Properties
import SDL3.Raw
import public SDL3.Filesystem.Types

%default total

||| Static container access permissions.
|||
public export
data StorageAccess = StorageReadOnly | StorageReadWrite

||| A scoped storage container with a shared, invalidatable resource slot.
|||
export
data Storage : StorageAccess -> Type where
  MkStorage : Resource AnyPtr -> Storage access

||| Validates canonical portable storage path components.
|||
validComponents : List Char -> List Char -> Bool
validComponents acc [] = not (null acc) && acc /= ['.'] && acc /= ['.', '.']
validComponents acc ('/' :: rest) =
  not (null acc) && acc /= ['.'] && acc /= ['.', '.'] && validComponents [] rest
validComponents acc (c :: rest) =
  c /= '\0' && c /= '\\' && c /= ':' && validComponents (c :: acc) rest

||| Accepts canonical relative paths, with an empty string denoting the root.
||| Rejects dot components, alternate separators, NUL and drive-style paths.
||| This is not a sandbox or symlink containment guarantee.
|||
public export
validStoragePath : String -> Bool
validStoragePath path = path == "" || validComponents [] (unpack path)

||| Validates a non-root path suitable for a file or mutation.
|||
public export
validStorageEntryPath : String -> Bool
validStorageEntryPath path = path /= "" && validStoragePath path

||| Constructs a storage validation error.
|||
invalid : String -> String -> IO (Either SDLError a)
invalid op message = pure (Left (MkSDLError op message))

||| Runs an action only after a successful result.
|||
thenResult : IO (Either SDLError a) -> (a -> IO (Either SDLError b)) ->
             IO (Either SDLError b)
thenResult operation action = do
  result <- operation
  case result of
    Left err => pure (Left err)
    Right value => action value

||| Preserves the primary error while reporting any secondary close failure.
|||
combineClose : Either SDLError a -> Either SDLError () -> Either SDLError a
combineClose result (Right ()) = result
combineClose (Right _) (Left err) = Left err
combineClose (Left err) (Left closeErr) =
  Left (MkSDLError err.operation (err.message ++ " (close: " ++ show closeErr ++ ")"))

||| Owns storage until the callback returns and reports a failed close or flush.
||| SDL consumes the handle even if closing fails.
|||
withStorage : IO (Either SDLError AnyPtr) ->
              (Storage access -> IO (Either SDLError a)) -> IO (Either SDLError a)
withStorage acquire action = do
  closed <- newIORef (Right ())
  result <- withResource acquire
    (\ptr => do
      outcome <- check "SDL_CloseStorage" (prim__storageClose ptr)
      writeIORef closed outcome)
    (action . MkStorage)
  cleanup <- readIORef closed
  pure (combineClose result cleanup)

||| Borrows optional backend properties for a synchronous open operation.
|||
withStorageProperties : String -> Maybe Properties ->
                        (Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
withStorageProperties _ Nothing action = action 0
withStorageProperties op (Just props) action = unsafeWithPropertiesId op props action

||| Opens read-only application content storage using an optional native root override.
||| Nothing selects the platform default. The container may initially be unready.
|||
export
withTitleStorage : Maybe String -> Maybe Properties ->
                   (Storage StorageReadOnly -> IO (Either SDLError a)) -> IO (Either SDLError a)
withTitleStorage root props action =
  if maybe False (not . validFilesystemPath) root
    then invalid "SDL_OpenTitleStorage" "Expected a nonempty root without NUL bytes"
    else withStorageProperties "SDL_OpenTitleStorage" props $ \id =>
      withStorage (openNative "SDL_OpenTitleStorage"
        (prim__storageOpenTitle (maybe "" (\value => value) root) (maybe 0 (const 1) root) id)) action

||| Opens writable persistent application storage for a specific organization and app.
||| Keep the scope short so the backend can finalize and flush the batch on close.
|||
export
withUserStorage : String -> String -> Maybe Properties ->
                  (Storage StorageReadWrite -> IO (Either SDLError a)) -> IO (Either SDLError a)
withUserStorage org app props action =
  if not (validPreferenceComponent org && validPreferenceComponent app)
    then invalid "SDL_OpenUserStorage" "Expected valid organization and application components"
    else withStorageProperties "SDL_OpenUserStorage" props $ \id =>
      withStorage (openNative "SDL_OpenUserStorage" (prim__storageOpenUser org app id)) action

||| Opens writable local storage rooted at an explicit native directory.
||| Intended for local tools and development rather than portable user saves.
|||
export
withFileStorage : String -> (Storage StorageReadWrite -> IO (Either SDLError a)) -> IO (Either SDLError a)
withFileStorage root action =
  if validFilesystemPath root
    then withStorage (openNative "SDL_OpenFileStorage" (prim__storageOpenFile root)) action
    else invalid "SDL_OpenFileStorage" "Expected a nonempty root without NUL bytes"

||| Requests readiness once, without waiting or spinning the application's event loop.
|||
export
storageReady : Storage access -> IO (Either SDLError Bool)
storageReady (MkStorage resource) = useResource "SDL_StorageReady" resource $ \ptr =>
  boolQuery (prim__storageReady ptr)

||| Rejects closed and unready containers before invoking a storage operation.
|||
withReadyStorage : String -> Storage access -> (AnyPtr -> IO (Either SDLError a)) ->
                   IO (Either SDLError a)
withReadyStorage op (MkStorage resource) action = useResource op resource $ \ptr => do
  ready <- primIO (prim__storageReady ptr)
  if ready == 0 then invalid op "Storage container is not ready" else action ptr

||| Validates a root-capable or non-root path and checks readiness.
|||
withStoragePath : String -> Storage access -> Bool -> String ->
                  (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
withStoragePath op storage allowRoot path action =
  if validStoragePath path && (allowRoot || path /= "")
    then withReadyStorage op storage action
    else invalid op "Expected a canonical relative storage path"

||| Queries remaining writable bytes, preserving zero and the entire unsigned range.
||| SDL does not provide a separate failure indicator or reservation guarantee.
|||
export
getStorageSpaceRemaining : Storage StorageReadWrite -> IO (Either SDLError Nat)
getStorageSpaceRemaining storage = withReadyStorage "SDL_GetStorageSpaceRemaining" storage $ \ptr =>
  Right . cast <$> primIO (prim__storageSpaceRemaining ptr)

||| Queries the exact file size, preserving empty files as successful zero sizes.
|||
export
getStorageFileSize : Storage access -> String -> IO (Either SDLError Nat)
getStorageFileSize storage path = withStoragePath "SDL_GetStorageFileSize" storage False path $ \ptr =>
  withSnapshot "SDL_GetStorageFileSize" (prim__storageFileSize ptr path)
    (\snapshot => cast <$> primIO (prim__storageSizeValue snapshot))

||| Reads the full file into an exactly sized live native byte buffer.
||| On failure the caller must not assume the buffer is unchanged.
|||
export
readStorageFile : {n : Nat} -> Storage access -> String -> ByteBuffer n -> IO (Either SDLError ())
readStorageFile storage path buffer =
  if n > 18446744073709551615 then invalid "SDL_ReadStorageFile" "Size exceeds 64 bits"
    else withStoragePath "SDL_ReadStorageFile" storage False path $ \ptr =>
      unsafeWithBufferPtr "SDL_ReadStorageFile" buffer $ \bytes =>
        check "SDL_ReadStorageFile" (prim__storageReadFile ptr path bytes (cast n))

||| Reads a file into a scoped buffer after checking the caller's allocation limit.
||| The callback receives the exact runtime length. SDL may reject concurrent file changes.
|||
export
withStorageFileBytes : Nat -> Storage access -> String ->
                       ((n : Nat) -> ByteBuffer n -> IO (Either SDLError a)) -> IO (Either SDLError a)
withStorageFileBytes limit storage path action =
  thenResult (getStorageFileSize storage path) $ \size =>
    if size > limit then invalid "SDL_ReadStorageFile" "File exceeds caller byte limit"
      else withBytes size $ \buffer =>
        thenResult (readStorageFile storage path buffer) (\_ => action size buffer)

||| Writes all bytes, including empty files, to a writable storage container.
||| This does not promise atomic replacement or durability before close.
|||
export
writeStorageFile : {n : Nat} -> Storage StorageReadWrite -> String -> ByteBuffer n -> IO (Either SDLError ())
writeStorageFile storage path buffer =
  if n > 18446744073709551615 then invalid "SDL_WriteStorageFile" "Size exceeds 64 bits"
    else withStoragePath "SDL_WriteStorageFile" storage False path $ \ptr =>
      unsafeWithBufferPtr "SDL_WriteStorageFile" buffer $ \bytes =>
        check "SDL_WriteStorageFile" (prim__storageWriteFile ptr path bytes (cast n))

||| Retrieves copied path metadata, including the root if supported by the backend.
|||
export
getStoragePathInfo : Storage access -> String -> IO (Either SDLError PathInfo)
getStoragePathInfo storage path = withStoragePath "SDL_GetStoragePathInfo" storage True path $ \ptr =>
  withSnapshot "SDL_GetStoragePathInfo" (prim__storagePathInfo ptr path) decodePathInfo

||| Probes the path, preserving native failure diagnostics.
|||
export
checkStoragePathExists : Storage access -> String -> IO (Either SDLError ())
checkStoragePathExists storage path = withStoragePath "SDL_GetStoragePathInfo" storage True path $ \ptr =>
  check "SDL_GetStoragePathInfo" (prim__storagePathExists ptr path)

||| Probes the path. False may also mean an inaccessible path.
|||
export
storagePathExists : Storage access -> String -> IO (Either SDLError Bool)
storagePathExists storage path = withStoragePath "SDL_GetStoragePathInfo" storage True path $ \ptr =>
  boolQuery (prim__storagePathExists ptr path)

||| Creates a directory inside writable storage.
|||
export
createStorageDirectory : Storage StorageReadWrite -> String -> IO (Either SDLError ())
createStorageDirectory storage path = withStoragePath "SDL_CreateStorageDirectory" storage False path $ \ptr =>
  check "SDL_CreateStorageDirectory" (prim__storageCreateDirectory ptr path)

||| Removes an entry, never the root container.
|||
export
removeStoragePath : Storage StorageReadWrite -> String -> IO (Either SDLError ())
removeStoragePath storage path = withStoragePath "SDL_RemoveStoragePath" storage False path $ \ptr =>
  check "SDL_RemoveStoragePath" (prim__storageRemovePath ptr path)

||| Checks two canonical non-root mutation paths.
|||
withStoragePaths : String -> Storage StorageReadWrite -> String -> String ->
                   (AnyPtr -> IO (Either SDLError ())) -> IO (Either SDLError ())
withStoragePaths op storage source target action =
  if source == target || not (validStorageEntryPath source && validStorageEntryPath target)
    then invalid op "Expected distinct canonical relative entry paths"
    else withReadyStorage op storage action

||| Renames an entry inside writable storage, subject to backend support.
|||
export
renameStoragePath : Storage StorageReadWrite -> String -> String -> IO (Either SDLError ())
renameStoragePath storage source target = withStoragePaths "SDL_RenameStoragePath" storage source target $ \ptr =>
  check "SDL_RenameStoragePath" (prim__storageRenamePath ptr source target)

||| Copies a file within writable storage, subject to backend support.
|||
export
copyStorageFile : Storage StorageReadWrite -> String -> String -> IO (Either SDLError ())
copyStorageFile storage source target = withStoragePaths "SDL_CopyStorageFile" storage source target $ \ptr =>
  check "SDL_CopyStorageFile" (prim__storageCopyFile ptr source target)

||| Enumerates copied entries synchronously and supports native early termination.
||| The empty path enumerates the container root.
|||
export
foldStorageDirectory : Storage access -> String -> a ->
                       (a -> DirectoryEntry -> IO (Either SDLError (DirectoryStep a))) ->
                       IO (Either SDLError (DirectoryResult a))
foldStorageDirectory storage path initial step =
  withStoragePath "SDL_EnumerateStorageDirectory" storage True path $ \ptr =>
    foldNativeDirectory "SDL_EnumerateStorageDirectory" (prim__storageEnumerateDirectory ptr path) initial step

||| Enumerates with a callback and no additional accumulator.
|||
export
enumerateStorageDirectory : Storage access -> String ->
                            (DirectoryEntry -> IO (Either SDLError (DirectoryStep ()))) ->
                            IO (Either SDLError (DirectoryResult ()))
enumerateStorageDirectory storage path action = foldStorageDirectory storage path () (\_, entry => action entry)

||| Collects immediate entries in native order.
|||
export
listStorageDirectory : Storage access -> String -> IO (Either SDLError (List DirectoryEntry))
listStorageDirectory storage path =
  map (map (reverse . value)) (foldStorageDirectory storage path [] (\entries, entry =>
    pure (Right (ContinueDirectory (entry :: entries)))))

||| Copies matching paths with a caller-specified managed result-count limit.
||| The limit does not bound SDL's native search or allocation.
|||
export
globStorageDirectoryWithin : Nat -> Storage access -> String -> Maybe String -> GlobCase ->
                             IO (Either SDLError (List String))
globStorageDirectoryWithin limit storage path pattern policy =
  withStoragePath "SDL_GlobStorageDirectory" storage True path $ \ptr =>
    if maybe False (not . validStoragePath) pattern
      then invalid "SDL_GlobStorageDirectory" "Expected a canonical relative glob pattern"
      else let (nativePattern, present) = globPattern pattern in
        decodeGlobWithin "SDL_GlobStorageDirectory" limit
          (prim__storageGlob ptr path nativePattern present (globCaseTag policy))

||| Returns copied paths matching SDL's wildcard syntax.
|||
export
globStorageDirectory : Storage access -> String -> Maybe String -> GlobCase ->
                       IO (Either SDLError (List String))
globStorageDirectory = globStorageDirectoryWithin 2147483647
