# Storage containers

`SDL3.Storage` is exported through the umbrella `SDL3` module. It
complements the [I/O stream](IOStreams.md) and [filesystem](Filesystem.md) APIs.
Storage models portable application content and persistent user data
as separate containers, rather than assuming that the application
directory is writable. No SDL video, audio or GPU subsystem is needed.
Call `prepareMain` before using the managed API.

## Container access

```idris
public export
data StorageAccess = StorageReadOnly | StorageReadWrite
```

The opaque `Storage access` type is indexed by access permissions.
Reads, metadata, directory enumeration and globbing work for any
container. Write, copy, rename, create and remove operations require
`Storage StorageReadWrite`. The compiler rejects title storage passed
to those functions. The index describes permissions, not whether a
specific backend implements every operation.

| Function | Access | Purpose |
| --- | --- | --- |
| `withTitleStorage root props` | Read-only | Application content |
| `withUserStorage org app props` | Read/write | Persistent user data |
| `withFileStorage root` | Read/write | Local development and tools |

Title storage accepts a `Maybe String` native root override. `Nothing`
selects the backend default (typically the application's base path).
User storage uses stable organization and application names, validated
using the same rules as [preference paths](Filesystem.md). On desktop this can create a user data directory, while
other platforms may select a platform-specific storage backend.
Generic file storage requires an explicit nonempty native root.

Title and user storage accept `Maybe Properties`. Use `Nothing` for
default backend configuration. A supplied property group must be
live. The group is held for the synchronous open and the surrounding
storage scope, and the managed code does not retain its identifier.
Backend-specific property keys and meanings remain SDL-defined.

All three operations close and invalidate the handle when the callback
returns either success or error. SDL consumes the container even if
closing reports an error, and a close error can indicate a failed
save flush. On success, a failed close is returned to the caller.
If the callback and close both fail, the callback error remains
primary and the close diagnostic is appended. Escaped aliases return
a structured closed-resource error. An active scope prevents premature
SDL shutdown. As elsewhere in the library, arbitrary runtime
exceptions are not caught by these scopes.

## Readiness and space

```idris
storageReady : Storage access -> IO (Either SDLError Bool)
getStorageSpaceRemaining : Storage StorageReadWrite ->
                           IO (Either SDLError Nat)
```

Opening a container does not mean that it is ready. A false result
from `storageReady` is a normal state, not an SDL failure. The
managed file and directory operations reject containers that are not
ready. Poll readiness from your application event loop and continue
rendering/processing events as needed. There is no spin-wait or
implicit unbounded retry in this module.

The space query preserves the unsigned 64-bit result as a Nat.
Zero is possible, and SDL exposes no separate error indicator for
this query. The result is not a reservation or a guarantee that a
subsequent write succeeds.

## Whole-file I/O

SDL storage uses complete files instead of arbitrary streams.

```idris
getStorageFileSize : Storage access -> String -> IO (Either SDLError Nat)

readStorageFile : {n : Nat} -> Storage access -> String ->
                  ByteBuffer n -> IO (Either SDLError ())

writeStorageFile : {n : Nat} -> Storage StorageReadWrite -> String ->
                   ByteBuffer n -> IO (Either SDLError ())

withStorageFileBytes : Nat -> Storage access -> String ->
                       ((n : Nat) -> ByteBuffer n -> IO (Either SDLError a)) ->
                       IO (Either SDLError a)
```

The buffer size is the size of the complete transfer. The shim checks
the file size before native reads to reject undersized or oversized
buffers even when a backend might accept a partial read. It checks
native size representability as well. Zero-byte buffers are supported
(the native allocation contains a sentinel byte). A backend can
still reject a transfer. A failed read may have touched the buffer;
do not use it as if populated successfully.

`withStorageFileBytes limit storage path action` queries the file size
before any buffer allocation and rejects files larger than the
caller's byte limit. The runtime length and matching indexed buffer
are available to the callback. The buffer is freed and invalidated
when the callback returns. A subsequent change in file size can cause
the read to fail: the size check and read are not an atomic operation.

For example, loading an existing save (after readiness is confirmed):

```idris
withStorageFileBytes 1048576 storage "saves/slot.bin" $ \n, bytes => do
  putStrLn ("Loaded " ++ show n ++ " bytes")
  pure (Right ())
```

Use the [memory streams and serialization routines](IOStreams.md) with a
live `ByteBuffer n` to encode and decode application data.
A zero-size buffer cannot back a fixed-size IOStream, but it can be
used directly with the storage functions.

Writing replaces file contents according to backend semantics. The
API does not guarantee transactional atomicity, durable atomic
replacement, encryption or conflict-free cloud synchronization.
Keep user-storage scopes short, explicitly handle close errors and
avoid assuming that successful writes alone imply persistence.

## Paths and directory operations

Storage uses paths relative to the container root, not the process
current directory. The managed API deliberately accepts a stricter
canonical subset of SDL storage paths:

- Use slash-separated components, no leading or trailing slash.
- Use the empty string for the root in metadata and enumeration.
- Reject empty components, dot/dot-dot, NUL, backslash and colon.
- File reads/writes and all mutations require a non-root path.
- Copy and rename reject identical source and destination strings.

This validation is lexical only. It does not provide security
confinement, symlink resolution, alias detection or permission
guarantees. The native roots passed to the container open operations
are ordinary filesystem paths, distinct from the relative entry paths.

| Operation | Purpose |
| --- | --- |
| `getStoragePathInfo` | Copied `PathInfo` metadata |
| `storagePathExists` | Boolean native path probe |
| `checkStoragePathExists` | Probe retaining diagnostic errors |
| `createStorageDirectory` | Create a directory |
| `removeStoragePath` | Remove an entry |
| `copyStorageFile` | Copy within the same container |
| `renameStoragePath` | Rename within the same container |
| `foldStorageDirectory` | Stateful synchronous enumeration |
| `enumerateStorageDirectory` | Unit-accumulator callback |
| `listStorageDirectory` | Collect immediate entries |
| `globStorageDirectory` | Native wildcard matching |
| `globStorageDirectoryWithin` | Limit managed result decoding |

Not every backend supports directory creation, mutation or globbing.
The Boolean path probe returns false for missing or inaccessible
entries; use the diagnostic form if distinguishing native failure is
important.

The enumeration and glob APIs share the copied metadata and directory
types from [filesystem management](Filesystem.md). Native callback early termination and callback
errors are preserved. Enumeration of the storage root produces an
empty directory prefix, while nested callbacks produce a root-relative
prefix ending in slash. `directoryEntryPath` returns the combined
entry name. Avoid mutating the container from an enumeration callback
or assuming that a backend supports reentrant operations.

Globbing accepts `Nothing` for no pattern and uses SDL's wildcard and
case-matching policy. A supplied pattern is subject to canonical path
validation (while allowing star and question-mark wildcards). The
managed result limit does not restrict the native traversal or
allocation. Returned glob strings are copied exactly as returned by
SDL, not rewritten or sorted.

## Example and tests

```sh
pack run sdl3-storage-example
```

The default example lists at most ten entries in read-only title
storage and never creates a user save. To explicitly create or
overwrite a four-byte example save in the dedicated
`idris2-sdl3/StorageExample` user storage namespace and read it back:

```sh
pack run sdl3-storage-example --write-example-save
```

The example leaves that file in place to demonstrate persistence.
It checks readiness once and reports an unready backend instead of
spinning. Integration tests use isolated file storage and title root
overrides, not the user's real application storage directory.

```sh
make verify
make -C support test
cd test
pack cleanbuild
pack run
```

The managed tests cover path validation, closed handles, bounded
allocations, whole-file transfers, zero-byte files, persistence over
close/reopen, read-only title storage, metadata, directory mutation,
callback errors and early termination, and glob result limits.

Custom SDL storage interfaces (client-defined native callback tables)
and asynchronous file operations are intentionally deferred. SDL's
built-in platform and generic backends are exposed through the three
scoped constructors.

## SDL references

- https://wiki.libsdl.org/SDL3/CategoryStorage
- https://wiki.libsdl.org/SDL3/SDL_OpenTitleStorage
- https://wiki.libsdl.org/SDL3/SDL_OpenUserStorage
- https://wiki.libsdl.org/SDL3/SDL_OpenFileStorage
- https://wiki.libsdl.org/SDL3/SDL_CloseStorage
- https://wiki.libsdl.org/SDL3/SDL_StorageReady
- https://wiki.libsdl.org/SDL3/SDL_GetStorageFileSize
- https://wiki.libsdl.org/SDL3/SDL_GetStorageSpaceRemaining
- https://wiki.libsdl.org/SDL3/SDL_ReadStorageFile
- https://wiki.libsdl.org/SDL3/SDL_WriteStorageFile
- https://wiki.libsdl.org/SDL3/SDL_EnumerateStorageDirectory
- https://wiki.libsdl.org/SDL3/SDL_GlobStorageDirectory
