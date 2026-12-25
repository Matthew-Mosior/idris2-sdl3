module SDL3.Filesystem

import Data.List
import SDL3.App
import SDL3.Error
import SDL3.Internal.Filesystem
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Raw
import public SDL3.Filesystem.Types

%default total

||| Validates a path before passing it to a native null-terminated string API.
||| This does not canonicalize paths or confine them to a sandbox.
|||
public export
validFilesystemPath : String -> Bool
validFilesystemPath path = path /= "" && not (elem '\0' (unpack path))

||| Checks a nonempty application or organization path component.
||| Platform-specific naming restrictions may still apply.
|||
public export
validPreferenceComponent : String -> Bool
validPreferenceComponent name =
  validFilesystemPath name && name /= "." && name /= ".." &&
  not (any (\c => ord c < 32 || elem c ['/', '\\', ':', '*', '?', '"', '<', '>', '|']) (unpack name))

||| Produces a structured validation error.
|||
invalid : String -> String -> IO (Either SDLError a)
invalid op message = pure (Left (MkSDLError op message))

||| Runs a main-thread filesystem operation without requiring a subsystem.
|||
withFilesystem : String -> IO (Either SDLError a) -> IO (Either SDLError a)
withFilesystem op action = do
  main <- requireMainThread op
  case main of
    Left err => pure (Left err)
    Right () => action

||| Validates a single path before entering the filesystem operation.
|||
withPath : String -> String -> IO (Either SDLError a) -> IO (Either SDLError a)
withPath op path action =
  if validFilesystemPath path then withFilesystem op action
    else invalid op "Expected a nonempty path without NUL bytes"

||| Retrieves a copied application base path.
||| The returned path is not necessarily writable.
|||
export
getBasePath : IO (Either SDLError String)
getBasePath = withFilesystem "SDL_GetBasePath" (checkedString "SDL_GetBasePath" prim__fsBasePath)

||| Retrieves an application-specific writable directory, creating it if needed.
||| Both organization and application must be nonempty path components.
|||
export
getPrefPath : String -> String -> IO (Either SDLError String)
getPrefPath org app =
  if not (validPreferenceComponent org && validPreferenceComponent app)
    then invalid "SDL_GetPrefPath" "Expected valid organization and application components"
    else withFilesystem "SDL_GetPrefPath" (checkedString "SDL_GetPrefPath" (prim__fsPrefPath org app))

||| Maps a user folder selector to its stable shim tag.
|||
folderTag : UserFolder -> Bits32
folderTag FolderHome = 0
folderTag FolderDesktop = 1
folderTag FolderDocuments = 2
folderTag FolderDownloads = 3
folderTag FolderMusic = 4
folderTag FolderPictures = 5
folderTag FolderPublicShare = 6
folderTag FolderSavedGames = 7
folderTag FolderScreenshots = 8
folderTag FolderTemplates = 9
folderTag FolderVideos = 10

||| Retrieves a copied user folder or an error if unsupported or unavailable.
|||
export
getUserFolder : UserFolder -> IO (Either SDLError String)
getUserFolder folder =
  withFilesystem "SDL_GetUserFolder" (checkedString "SDL_GetUserFolder" (prim__fsUserFolder (folderTag folder)))

||| Returns the process current directory, including its trailing separator.
|||
export
getCurrentDirectory : IO (Either SDLError String)
getCurrentDirectory =
  withFilesystem "SDL_GetCurrentDirectory" (checkedString "SDL_GetCurrentDirectory" prim__fsCurrentDirectory)

||| Creates a directory and any missing parent directories.
||| Success includes an already existing directory.
|||
export
createDirectory : String -> IO (Either SDLError ())
createDirectory path =
  withPath "SDL_CreateDirectory" path (check "SDL_CreateDirectory" (prim__fsCreateDirectory path))

||| Removes a file or an empty directory, never recursively.
|||
export
removePath : String -> IO (Either SDLError ())
removePath path =
  withPath "SDL_RemovePath" path (check "SDL_RemovePath" (prim__fsRemovePath path))

||| Validates both mutation paths and rejects an identical source and destination.
|||
withTwoPaths : String -> String -> String -> IO (Either SDLError ()) -> IO (Either SDLError ())
withTwoPaths op source target action =
  if not (validFilesystemPath source && validFilesystemPath target)
    then invalid op "Expected nonempty paths without NUL bytes"
    else if source == target then invalid op "Source and destination must differ"
      else withFilesystem op action

||| Renames a path within a filesystem and may replace an existing destination.
|||
export
renamePath : String -> String -> IO (Either SDLError ())
renamePath source target =
  withTwoPaths "SDL_RenamePath" source target (check "SDL_RenamePath" (prim__fsRenamePath source target))

||| Copies a file synchronously and may overwrite an existing destination.
||| The caller must ensure the source and target do not alias through other names.
|||
export
copyFile : String -> String -> IO (Either SDLError ())
copyFile source target =
  withTwoPaths "SDL_CopyFile" source target (check "SDL_CopyFile" (prim__fsCopyFile source target))

||| Probes whether SDL can resolve a path, keeping native failures as errors.
|||
export
checkPathExists : String -> IO (Either SDLError ())
checkPathExists path =
  withPath "SDL_GetPathInfo" path (check "SDL_GetPathInfo" (prim__fsPathExists path))

||| Returns SDL's Boolean path probe without treating an unavailable path as an error.
||| False can mean missing or inaccessible, not just absent. Use checkPathExists for diagnostics.
|||
export
pathExists : String -> IO (Either SDLError Bool)
pathExists path =
  withPath "SDL_GetPathInfo" path (Right . (/= 0) <$> primIO (prim__fsPathExists path))

||| Returns metadata for a path, following symbolic links as SDL does.
||| Missing paths and other native failures return SDLError.
|||
export
getPathInfo : String -> IO (Either SDLError PathInfo)
getPathInfo path =
  withPath "SDL_GetPathInfo" path (withSnapshot "SDL_GetPathInfo" (prim__fsPathInfo path) decodePathInfo)

||| Folds live directory entries in native order without collecting them first.
||| The callback can stop successfully or return a structured failure.
||| SDL does not retain the callback or its temporary entry pointer.
|||
export
foldDirectory : String -> a ->
                (a -> DirectoryEntry -> IO (Either SDLError (DirectoryStep a))) ->
                IO (Either SDLError (DirectoryResult a))
foldDirectory path initial step =
  withPath "SDL_EnumerateDirectory" path $
    withResource (pure (Right ())) (\_ => pure ()) $ \_ => do
      foldNativeDirectory "SDL_EnumerateDirectory" (prim__fsEnumerateDirectory path) initial step

||| Enumerates directory entries with a callback and no additional accumulator.
|||
export
enumerateDirectory : String -> (DirectoryEntry -> IO (Either SDLError (DirectoryStep ()))) ->
                     IO (Either SDLError (DirectoryResult ()))
enumerateDirectory path action = foldDirectory path () (\_, entry => action entry)

||| Collects copied immediate directory entries in native enumeration order.
|||
export
listDirectory : String -> IO (Either SDLError (List DirectoryEntry))
listDirectory path =
  map (map (reverse . value)) (foldDirectory path [] (\entries, entry =>
    pure (Right (ContinueDirectory (entry :: entries)))))

||| Bounds the number of glob entries decoded into Idris, not SDL's native search allocation.
||| Nothing passes a null pattern, while Just uses SDL's wildcard syntax.
|||
export
globDirectoryWithin : Nat -> String -> Maybe String -> GlobCase -> IO (Either SDLError (List String))
globDirectoryWithin limit path pattern policy =
  withPath "SDL_GlobDirectory" path $
    if maybe False (elem '\0' . unpack) pattern
      then invalid "SDL_GlobDirectory" "Glob pattern contains NUL bytes"
      else
        let (nativePattern, present) = globPattern pattern in
        decodeGlobWithin "SDL_GlobDirectory" limit
          (prim__fsGlob path nativePattern present (globCaseTag policy))

||| Returns copied matching paths relative to the search directory.
||| SDL controls wildcard traversal, case matching and result order.
|||
export
globDirectory : String -> Maybe String -> GlobCase -> IO (Either SDLError (List String))
globDirectory = globDirectoryWithin 2147483647
