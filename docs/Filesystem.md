# Filesystem management

`SDL3.Filesystem` and `SDL3.Filesystem.Types` are publicly available
through `SDL3`. They complement the file streams and bounded binary
file operations in [IOStreams.md](IOStreams.md). Call `prepareMain` before use.
No video, audio or GPU subsystem is required.

## Path discovery

| Function | Purpose |
| --- | --- |
| `getBasePath` | Application data or bundle resource directory |
| `getPrefPath org app` | Application-specific writable directory |
| `getCurrentDirectory` | Process current working directory |
| `getUserFolder folder` | Platform-defined user directory |

The application base and user folder functions return borrowed SDL
strings internally. The native shim copies them, and the Idris
wrapper releases only the copy. Preference and current directory
queries return allocated SDL strings, which are freed after copying.
No native path pointer escapes to the managed caller.

Discovery paths include the platform's trailing separator. The base
path is not necessarily writable. On macOS an application bundle
can use its resource directory as the base path.

`getPrefPath` may create the directory. Organization and application
names must be nonempty components, not "." or "..", and cannot use
path separators, NUL, ASCII control characters or common reserved
filename punctuation. This deliberately excludes SDL's legacy
organization-omission mode. The platform can impose additional naming
constraints. Choose stable names specific to your application.

`UserFolder` includes all eleven SDL folder selectors: home, desktop,
documents, downloads, music, pictures, public share, saved games,
screenshots, templates and videos. Not every platform supports each
selector. Unsupported or unavailable discovery returns `Left SDLError`.

## Metadata and path existence

```idris
public export
record PathInfo where
  constructor MkPathInfo
  kind : PathType
  size : Nat
  createdNS : Int64
  modifiedNS : Int64
  accessedNS : Int64
```

`PathType` distinguishes missing, file, directory, other and an unknown
native kind. The metadata is a copied snapshot and never retains
the native structure. File sizes are unsigned native sizes widened
to Nat. Timestamps are signed Unix-epoch nanoseconds, preserving
native values without assuming that the platform provides every
timestamp. Size is meaningful for regular files.

`getPathInfo path` reports native failures as structured errors.
SDL follows symbolic links, so this API reports the resolved target
rather than the link itself.

`pathExists path` returns SDL's Boolean existence probe. A false
result can mean the path is unavailable or inaccessible, not merely
absent. To retain the native diagnostic use `checkPathExists path`,
which fails with `SDLError` if SDL cannot resolve the path.
Neither result is a guarantee that a subsequent operation will
succeed, since the filesystem can change between operations.

## Filesystem mutations

| Function | Semantics |
| --- | --- |
| `createDirectory` | Creates a directory and missing parents |
| `removePath` | Removes a file or an empty directory |
| `renamePath` | Renames within a filesystem, potentially replacing the target |
| `copyFile` | Synchronously copies a file, potentially overwriting the target |

All return `Either SDLError ()`. Empty paths and embedded NUL bytes
are rejected before crossing the FFI. Copy and rename also reject
identical source and destination strings. They do not canonicalize
paths or detect all aliases through symbolic links, hard links,
relative components or case-insensitive filesystems.

Directory creation succeeds if the directory already exists.
If creating a nested path fails, parents already created may remain.
Removal is intentionally nonrecursive. Copies are not atomic and may
leave a partial target on failure. Renames across filesystems may fail.
These functions delegate overwrite behavior and platform permissions
to SDL. The caller is responsible for selecting the intended path and
avoiding aliased copy destinations.

## Directory enumeration

SDL enumerates entries through a synchronous callback. The C shim
adapts SDL's callback ABI to a fixed-width result tag. It exposes
only a temporary entry pointer inside the native callback. The
Idris wrapper copies both strings before invoking user code.

```idris
public export
record DirectoryEntry where
  constructor MkDirectoryEntry
  directory : String
  name : String

public export
data DirectoryStep a = ContinueDirectory a | StopDirectory a
```

`directoryEntryPath` concatenates the trailing-separator directory
and the entry name. It does not canonicalize the path or change the
native separator.

`foldDirectory` accepts an accumulator and a callback. The callback
can request continued enumeration, stop successfully with an updated
accumulator, or stop with a structured error.

```idris
foldDirectory path 0 $ \count, entry => do
  putStrLn entry.name
  let next = S count
  pure (Right (if next >= 10
    then StopDirectory next
    else ContinueDirectory next))
```

The return value contains the final accumulator and an explicit
`stopped` flag. Early stopping is passed through to SDL, not simulated
by constructing a complete list and truncating it. A callback error
is preserved even when SDL reports enumeration failure. An active
resource scope prevents SDL shutdown during the callback.

`enumerateDirectory` is a convenience wrapper with unit accumulator.
`listDirectory` collects copied immediate entries in native order.
An empty directory yields an empty list on success. Enumeration is
nonrecursive, result ordering is unspecified, and callers should
avoid mutating an actively enumerated directory. Copied entries
remain usable after the callback returns.

## Globbing

```idris
globDirectory :
  String -> Maybe String -> GlobCase ->
  IO (Either SDLError (List String))
```

SDL handles the matching and traversal. Use `Nothing` for a null
pattern (no filtering), or `Just pattern` for an explicit glob.
`GlobCaseSensitive` and `GlobCaseInsensitive` select matching
policy. SDL supports star and question-mark wildcards, and slash
separates subdirectories in patterns. Wildcards do not cross path
separators. This is SDL syntax, not a shell or regular expression.

```idris
globDirectory "assets" (Just "textures/*.png") GlobCaseInsensitive
```

Matches are paths relative to the search directory. Native order
is retained. No-match success is an empty list. The native
null-terminated string array is a single SDL allocation, not
individually owned strings. The shim retains it in a counted snapshot,
copies each selected string and frees the entire allocation exactly
once, including on a decoding error.

`globDirectoryWithin limit path pattern policy` validates the
result count before decoding it into Idris. The limit does not bound
SDL's native search or allocations. For bounded in-memory collection
of immediate entries, use `foldDirectory` and `StopDirectory` instead.

## Ownership and limitations

Managed filesystem operations follow the library's existing
main-thread policy. Returned strings and metadata are independent
of native pointer lifetimes. Enumeration callbacks run synchronously
on the calling thread and must return a value rather than throw an
arbitrary runtime exception. Scoped cleanup handles returned
`Either` results.

Paths are ordinary UTF-8 strings, not confined or security-verified
paths. The filesystem API does not provide path canonicalization, symbolic-link
operations, exclusive creation, recursive deletion, file watching,
permissions changes, atomic replacement or asynchronous filesystem
operations. SDL storage containers are covered separately in [Storage.md](Storage.md).

## Examples and validation

```sh
pack run sdl3-filesystem-example
pack run sdl3-filesystem-example src/SDL3
make verify
make -C support test
cd test
pack cleanbuild
pack run
```

The standalone example discovers local paths, enumerates at most
twenty entries and optionally reports Idris source glob matches.
It does not create directories or write files.

The tests use isolated fixture directories in the test working
directory and remove their own files and empty directories after
normal completion. They check discovery, metadata, all mutations,
callback completion and failure, early stop, missing and empty
directories, glob patterns, case policy and result limits. Tests
do not create preference directories in the user's home folder.
A valid preference path query can be exercised by an application
using its own stable organization and application names.

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_GetBasePath
- https://wiki.libsdl.org/SDL3/SDL_GetPrefPath
- https://wiki.libsdl.org/SDL3/SDL_GetUserFolder
- https://wiki.libsdl.org/SDL3/SDL_GetCurrentDirectory
- https://wiki.libsdl.org/SDL3/SDL_GetPathInfo
- https://wiki.libsdl.org/SDL3/SDL_PathInfo
- https://wiki.libsdl.org/SDL3/SDL_CreateDirectory
- https://wiki.libsdl.org/SDL3/SDL_RemovePath
- https://wiki.libsdl.org/SDL3/SDL_RenamePath
- https://wiki.libsdl.org/SDL3/SDL_CopyFile
- https://wiki.libsdl.org/SDL3/SDL_EnumerateDirectory
- https://wiki.libsdl.org/SDL3/SDL_GlobDirectory
