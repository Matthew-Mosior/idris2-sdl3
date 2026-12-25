# I/O streams and binary serialization

`SDL3.IOStream` and `SDL3.Serialization` are exported through `SDL3`.
They wrap SDL's synchronous I/O streams without requiring an initialized
video, audio or other device subsystem. Call `prepareMain` before use.

## Access-indexed streams

`IOStream access` is opaque and indexed by `IOAccess`.
The three access modes are `IOReadAccess`, `IOWriteAccess` and
`IOReadWriteAccess`. Read and write operations use erased automatic
`IOReadable` and `IOWritable` evidence, respectively, so an attempt
to write through a read-only handle is rejected during typechecking.

| Constructor | File mode | Access |
| --- | --- | --- |
| `IOReadFile` | rb | Read |
| `IOWriteFile` | wb | Write, truncate or create |
| `IOAppendFile` | ab | Write, append or create |
| `IOUpdateFile` | r+b | Read/write, must exist |
| `IOTruncateFile` | w+b | Read/write, truncate or create |
| `IOAppendUpdateFile` | a+b | Read/append, create if missing |

Use `withFileIOStream path mode action` to open a file and close it
automatically on either returned success or failure. Paths must be
nonempty and contain no NUL bytes. File modes are binary on every
platform. On update streams, seek or flush as appropriate when
switching between reading and writing. Append writes go to the end
regardless of the current read position.

## Memory streams

| Function | Ownership and access |
| --- | --- |
| `withMemoryIOStream` | Borrows a mutable `ByteBuffer n`, read/write |
| `withConstMemoryIOStream` | Borrows a `ByteBuffer n`, read-only |
| `withDynamicIOStream` | SDL owns and grows the storage, read/write |

The first two constructors require a positive buffer capacity within
the signed 64-bit stream-size limit. The backing buffer is not copied
or freed by the stream. The callback finishes and the stream closes
before the outer buffer expires. The read-only stream prevents writes
through its handle, not through other aliases of the backing buffer.
Do not modify such aliases while the const-memory stream is active.

The dynamic stream starts empty and owns its allocation. It may move
the backing memory when it grows, so the safe API never exposes the
dynamic memory pointer. Read it back using a seek and a separate
destination buffer. Fixed memory streams can clamp seeks to their
capacity, so always use the actual offset returned by `seekIO`.

Borrowed fixed memory and transfer buffers must not alias for nonempty
transfers. The managed layer conservatively rejects the same buffer
even if the intended ranges would not overlap.

## Transfers, status and positioning

```idris
readIO : {n : Nat} -> {auto 0 readable : IOReadable access} ->
         IOStream access -> ByteBuffer n -> IOByteRange ->
         IO (Either SDLError IOTransfer)
```

`IOByteRange` contains a byte offset and length into the buffer.
`fullIORange n` describes its entire capacity. The library checks
range arithmetic before narrowing to native integers, and the C shim
also checks the native capacity and range. Empty transfers at the
end of a live buffer are supported.

`IOTransfer` reports the number of bytes transferred, the SDL status
and the diagnostic string when applicable. EOF and short transfers
are ordinary results, not necessarily errors. A managed validation or
closed-handle failure returns `Left SDLError`. Native transfer failures
are represented in the transfer result so callers can account for
any bytes already transferred.

| Function | Purpose |
| --- | --- |
| `readIO` / `writeIO` | Partial bounded byte transfer |
| `readExactIO` / `writeExactIO` | Require the full count in one SDL call |
| `getIOStatus` | Last read/write status |
| `getIOSize` | Known stream size or structured error |
| `tellIO` | Current position |
| `seekIO` | Signed 64-bit offset from start, current position or end |
| `flushIO` | Flush a writable stream |

Exact operations fail on a short transfer without retrying or rolling
back any bytes already transferred. This avoids busy-waiting on
not-ready streams. SDL reports status changes in response to actual
read/write calls, not repeated status queries. Empty reads and writes
preserve the previous status. Seek offsets outside Sint64 and positive
relative positions that would overflow Sint64 are rejected.

`flushIO` and the scoped close operation report native failures.
SDL close invalidates the native handle even if its final flush
fails. The managed slot is invalidated before close and all escaped
aliases fail. A close failure is reported after a successful callback.
If the callback already failed, its primary operation and message
are preserved with the cleanup failure appended.

## Binary serialization

`SDL3.Serialization` provides checked integer serialization through
SDL's endian-aware scalar functions.

| Width | Read | Write |
| --- | --- | --- |
| 8-bit | `readU8IO`, `readS8IO` | `writeU8IO`, `writeS8IO` |
| 16-bit | `readU16IO`, `readS16IO` | `writeU16IO`, `writeS16IO` |
| 32-bit | `readU32IO`, `readS32IO` | `writeU32IO`, `writeS32IO` |
| 64-bit | `readU64IO`, `readS64IO` | `writeU64IO`, `writeS64IO` |

Unsigned values use Idris2's `Bits8`, `Bits16`, `Bits32` and
`Bits64` types. Signed values use the corresponding `Int8`, `Int16`,
`Int32` and `Int64` types. Multi-byte functions accept
`IOLittleEndian` or `IOBigEndian` explicitly. Single-byte functions
need no byte-order parameter. No integer value is reserved as an
error sentinel, including an all-ones unsigned 64-bit value.
Scalar reads and writes fail if SDL cannot transfer the whole value.
They do not roll back partial transfers.

A small serialized record:

```idris
withDynamicIOStream $ \stream => do
  result <- writeU16IO IOBigEndian stream 0x1234
  case result of
    Left err => pure (Left err)
    Right () => do
      position <- seekIO stream IOSeekStart 0
      case position of
        Left err => pure (Left err)
        Right _ => readU16IO IOBigEndian stream
```

The bytes are 0x12 and 0x34 regardless of machine endianness. Format
definitions, floating-point bit encodings, string encodings, length
prefixes and validation of application records remain caller-defined.

## Bounded file loading and saving

`withRemainingIO stream limit action` queries the size and cursor,
allocates exactly the remaining bytes up to a caller-supplied limit,
and passes a scoped `ByteBuffer n` and its capacity to the callback.
The position advances. Unsupported size/position queries and short
reads fail. It does not try to read unbounded pipes or other streams
of unknown size.

`withLoadedFileIO path limit action` opens a readable file, then invokes
the same bounded loader from the beginning. `saveFileIO path bytes
range` validates the range and live buffer before opening a file in
truncate mode, then writes the requested slice. It is not an atomic
replacement operation. A later error may leave a partial file.

## Ownership and limitations

All managed streams follow the existing main-thread resource policy.
No new SDL subsystem is needed. Do not use the same native stream
concurrently. Callback cleanup covers returned Either values, not
arbitrary runtime exceptions. The unsafe bridge is for synchronous
native operations only and must never close, retain or transfer the
stream pointer.

Custom SDL stream interfaces and raw property access are deferred,
as are asynchronous I/O, filesystem enumeration, storage containers,
floating-point helpers and generic application-level codecs.

## Example and validation

```sh
pack run sdl3-iostream-example
make verify
make -C support test
cd test
pack cleanbuild
pack run
```

The stream tests do not require a GPU, audio device or display. File
tests use a newly created test directory and remove their fixture
after normal completion. The native tests also exercise a test-only
custom interface that reports not-ready status and close failure.

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_IOFromFile
- https://wiki.libsdl.org/SDL3/SDL_IOFromMem
- https://wiki.libsdl.org/SDL3/SDL_IOFromConstMem
- https://wiki.libsdl.org/SDL3/SDL_IOFromDynamicMem
- https://wiki.libsdl.org/SDL3/SDL_GetIOStatus
- https://wiki.libsdl.org/SDL3/SDL_ReadIO
- https://wiki.libsdl.org/SDL3/SDL_WriteIO
- https://wiki.libsdl.org/SDL3/SDL_SeekIO
- https://wiki.libsdl.org/SDL3/SDL_GetIOSize
- https://wiki.libsdl.org/SDL3/SDL_FlushIO
- https://wiki.libsdl.org/SDL3/SDL_CloseIO
- https://wiki.libsdl.org/SDL3/SDL_ReadU64BE
