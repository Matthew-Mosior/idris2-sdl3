module SDL3.Filesystem.Types

%default total

||| SDL's portable classification of a resolved filesystem path.
|||
public export
data PathType = PathMissing | PathFile | PathDirectory | PathOther | PathUnknown

public export
Eq PathType where
  PathMissing == PathMissing = True
  PathFile == PathFile = True
  PathDirectory == PathDirectory = True
  PathOther == PathOther = True
  PathUnknown == PathUnknown = True
  _ == _ = False

public export
Show PathType where
  show PathMissing = "missing"
  show PathFile = "file"
  show PathDirectory = "directory"
  show PathOther = "other"
  show PathUnknown = "unknown"

||| A copied metadata snapshot with signed Unix-epoch nanosecond timestamps.
||| The size is meaningful for regular files, and timestamps may be unavailable.
|||
public export
record PathInfo where
  constructor MkPathInfo
  kind : PathType
  size : Nat
  createdNS : Int64
  modifiedNS : Int64
  accessedNS : Int64

||| Platform-provided user folder selectors.
||| Not all folders are supported on every platform.
|||
public export
data UserFolder = FolderHome | FolderDesktop | FolderDocuments | FolderDownloads
                | FolderMusic | FolderPictures | FolderPublicShare | FolderSavedGames
                | FolderScreenshots | FolderTemplates | FolderVideos

||| Matching policy for native SDL glob patterns.
|||
public export
data GlobCase = GlobCaseSensitive | GlobCaseInsensitive

||| One copied directory entry. The directory ends with a native separator,
||| or is empty for the storage container root.
|||
public export
record DirectoryEntry where
  constructor MkDirectoryEntry
  directory : String
  name : String

||| Returns the path of a copied enumeration entry.
|||
public export
directoryEntryPath : DirectoryEntry -> String
directoryEntryPath entry = entry.directory ++ entry.name

||| Updates an enumeration accumulator and chooses whether to continue.
|||
public export
data DirectoryStep a = ContinueDirectory a | StopDirectory a

||| The accumulated result and whether the callback requested an early stop.
|||
public export
record DirectoryResult a where
  constructor MkDirectoryResult
  value : a
  stopped : Bool
