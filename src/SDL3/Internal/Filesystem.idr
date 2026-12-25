module SDL3.Internal.Filesystem

import Data.IORef
import SDL3.Error
import SDL3.Raw
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Filesystem.Types

%default total

||| Maps a normalized SDL path type to a portable selector.
|||
pathTypeFromTag : Bits32 -> PathType
pathTypeFromTag 0 = PathMissing
pathTypeFromTag 1 = PathFile
pathTypeFromTag 2 = PathDirectory
pathTypeFromTag 3 = PathOther
pathTypeFromTag _ = PathUnknown

||| Copies path metadata without retaining a native pointer.
|||
export
decodePathInfo : AnyPtr -> IO PathInfo
decodePathInfo ptr = do
  kind <- pathTypeFromTag <$> primIO (prim__fsPathType ptr)
  size <- primIO (prim__fsPathSize ptr)
  created <- primIO (prim__fsPathCreated ptr)
  modified <- primIO (prim__fsPathModified ptr)
  accessed <- primIO (prim__fsPathAccessed ptr)
  pure (MkPathInfo kind (cast size) created modified accessed)

||| Copies a borrowed directory callback entry before returning to native code.
|||
decodeEntry : String -> AnyPtr -> IO (Either SDLError DirectoryEntry)
decodeEntry op ptr = do
  dir <- checkedString op (prim__fsEntryDirectory ptr)
  case dir of
    Left err => pure (Left err)
    Right directory => map (map (MkDirectoryEntry directory))
      (checkedString op (prim__fsEntryName ptr))

||| Executes one synchronous callback and stores the updated accumulator or failure.
|||
directoryCallback : String -> IORef (Either SDLError (DirectoryResult a)) ->
                    (a -> DirectoryEntry -> IO (Either SDLError (DirectoryStep a))) ->
                    AnyPtr -> IO Bits32
directoryCallback op state step ptr = do
  current <- readIORef state
  case current of
    Left _ => pure 2
    Right current =>
      if current.stopped then pure 1
        else do
          decoded <- decodeEntry op ptr
          outcome <- the (IO (Either SDLError (DirectoryStep a))) $ case decoded of
            Left err => pure (Left err)
            Right entry => step current.value entry
          case outcome of
            Left err => do
              writeIORef state (Left err)
              pure 2
            Right (ContinueDirectory next) => do
              writeIORef state (Right (MkDirectoryResult next False))
              pure 0
            Right (StopDirectory next) => do
              writeIORef state (Right (MkDirectoryResult next True))
              pure 1

||| Folds a synchronous native enumeration, preserving callback errors.
||| The caller must hold the enclosing main-thread resource scope.
|||
export
foldNativeDirectory : String -> ((AnyPtr -> PrimIO Bits32) -> PrimIO Bits32) ->
                      a -> (a -> DirectoryEntry -> IO (Either SDLError (DirectoryStep a))) ->
                      IO (Either SDLError (DirectoryResult a))
foldNativeDirectory op enumerate initial step = do
  state <- newIORef (Right (MkDirectoryResult initial False))
  clearError
  ok <- primIO (enumerate (\p => toPrim (directoryCallback op state step p)))
  result <- readIORef state
  case result of
    Left err => pure (Left err)
    Right value => if ok == 0 then Left <$> failure op else pure (Right value)

||| Maps glob case policy to its native shim flag.
|||
export
globCaseTag : GlobCase -> Bits32
globCaseTag GlobCaseSensitive = 0
globCaseTag GlobCaseInsensitive = 1

||| Selects a native null pattern or a caller-provided filter.
|||
export
globPattern : Maybe String -> (String, Bits32)
globPattern Nothing = ("", 0)
globPattern (Just p) = (p, 1)

||| Copies a bounded number of matches and releases the complete native snapshot.
|||
export
decodeGlobWithin : String -> Nat -> PrimIO AnyPtr -> IO (Either SDLError (List String))
decodeGlobWithin op limit acquire =
  withResource (openNative op acquire) (primIO . prim__fsDestroyGlob) $ \resource =>
    useResource op resource $ \ptr => do
      count <- primIO (prim__fsGlobCount ptr)
      if cast count > limit
        then pure (Left (MkSDLError op "Glob result exceeds caller limit"))
        else collectChecked (cast count) 0 (\index => checkedString op (prim__fsGlobAt ptr index))
