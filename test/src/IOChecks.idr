module IOChecks

import Data.Fin
import SDL3
import System
import System.Directory
import System.File

%default covering

||| Extracts an expected successful result.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Expects a structured failure.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected stream failure"

||| Checks a stream assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: I/O " ++ label)

||| Checks arbitrarily large range bounds without allocating memory.
|||
rangeChecks : IO ()
rangeChecks = do
  assert "range zero at end" (validIORange 4 (MkIOByteRange 4 0))
  assert "range invalid offset" (not (validIORange 4 (MkIOByteRange 5 0)))
  assert "range overflow" (not (validIORange 18446744073709551615 (MkIOByteRange 18446744073709551615 1)))
  assert "range capacity overflow" (not (validIORange 18446744073709551616 (MkIOByteRange 0 0)))
  assert "max signed seek" (validIOOffset 9223372036854775807)
  assert "min signed seek" (validIOOffset (-9223372036854775808))
  assert "seek overflow" (not (validIOOffset 9223372036854775808))
  assert "seek underflow" (not (validIOOffset (-9223372036854775809)))

||| Checks fixed memory borrowing, transfer bounds, EOF and alias invalidation.
|||
fixedChecks : IO (Either SDLError ())
fixedChecks = withBytes 8 $ \backing =>
  withBytes 4 $ \bytes => do
    ok !(writeByte bytes FZ 11)
    ok !(writeByte bytes (FS FZ) 22)
    ok !(writeByte bytes (FS (FS FZ)) 33)
    ok !(writeByte bytes (FS (FS (FS FZ))) 44)
    escaped <- ok !(withMemoryIOStream backing $ \stream => do
      assert "fixed stream size" (!(ok !(getIOSize stream)) == 8)
      assert "initial position" (!(ok !(tellIO stream)) == 0)
      assert "initial status" (!(ok !(getIOStatus stream)) == IOReady)
      bad !(readIO stream backing (fullIORange 8))
      bad !(writeIO stream backing (fullIORange 8))
      bad !(readIO stream bytes (MkIOByteRange 3 2))
      bad !(writeIO stream bytes (MkIOByteRange 18446744073709551615 1))
      assert "invalid transfers did not advance" (!(ok !(tellIO stream)) == 0)
      ok !(writeExactIO stream bytes (MkIOByteRange 1 3))
      assert "seek start" (!(ok !(seekIO stream IOSeekStart 0)) == 0)
      assert "first byte" (!(ok !(readU8IO stream)) == 22)
      bad !(seekIO stream IOSeekCurrent 9223372036854775807)
      bad !(seekIO stream IOSeekStart 9223372036854775808)
      assert "seek current" (!(ok !(seekIO stream IOSeekCurrent 1)) == 2)
      assert "second offset byte" (!(ok !(readU8IO stream)) == 44)
      assert "seek end" (!(ok !(seekIO stream IOSeekEnd (-2))) == 6)
      short <- ok !(readIO stream bytes (fullIORange 4))
      assert "short read count" (short.transferred == 2)
      eof <- ok !(readIO stream bytes (fullIORange 4))
      assert "EOF" (eof.transferred == 0 && eof.status == IOEndOfFile)
      zero <- ok !(readIO stream bytes (MkIOByteRange 4 0))
      assert "zero preserves EOF" (zero.transferred == 0 && zero.status == IOEndOfFile)
      bad !(readExactIO stream bytes (fullIORange 4))
      bad !(readU8IO stream)
      _ <- ok !(seekIO stream IOSeekStart 7)
      shortWrite <- ok !(writeIO stream bytes (fullIORange 4))
      assert "short write count" (shortWrite.transferred == 1)
      _ <- ok !(seekIO stream IOSeekStart 7)
      bad !(writeExactIO stream bytes (fullIORange 4))
      bad !shutdown
      pure (Right stream))
    bad !(getIOStatus escaped)
    bad !(seekIO escaped IOSeekStart 0)
    bad !(readU8IO escaped)
    bad !(writeIO escaped bytes (fullIORange 4))
    assert "borrowed bytes survive close" (!(ok !(readByte backing FZ)) == 22)
    ok !(withConstMemoryIOStream backing $ \stream => do
      assert "read-only stream" (!(ok !(readU8IO stream)) == 22)
      pure (Right ()))
    failed <- withMemoryIOStream {a = ()} backing $ \stream =>
      pure (Left (MkSDLError "test" "intentional stream callback failure"))
    case failed of
      Left err => assert "original error preserved" (err.operation == "test")
      Right () => die "Expected callback failure"
    pure (Right ())

||| Exercises exact endian layouts, signed limits and dynamic growth.
|||
scalarChecks : IO (Either SDLError ())
scalarChecks = withDynamicIOStream $ \stream => do
  assert "initial dynamic size" (!(ok !(getIOSize stream)) == 0)
  ok !(writeU8IO stream 255)
  ok !(writeS8IO stream (-128))
  ok !(writeU16IO IOBigEndian stream 0x1234)
  ok !(writeU16IO IOLittleEndian stream 0x1234)
  ok !(writeS16IO IOBigEndian stream (-32768))
  ok !(writeS16IO IOLittleEndian stream (-2))
  ok !(writeU32IO IOBigEndian stream 0x89abcdef)
  ok !(writeU32IO IOLittleEndian stream 0xffffffff)
  ok !(writeS32IO IOBigEndian stream (-2147483648))
  ok !(writeS32IO IOLittleEndian stream (-3))
  ok !(writeU64IO IOBigEndian stream 0xffffffffffffffff)
  ok !(writeU64IO IOLittleEndian stream 0x0102030405060708)
  ok !(writeS64IO IOBigEndian stream (-9223372036854775808))
  ok !(writeS64IO IOLittleEndian stream (-4))
  assert "dynamic size" (!(ok !(getIOSize stream)) == 58)
  _ <- ok !(seekIO stream IOSeekStart 2)
  assert "BE byte 1" (!(ok !(readU8IO stream)) == 0x12)
  assert "BE byte 2" (!(ok !(readU8IO stream)) == 0x34)
  assert "LE byte 1" (!(ok !(readU8IO stream)) == 0x34)
  assert "LE byte 2" (!(ok !(readU8IO stream)) == 0x12)
  _ <- ok !(seekIO stream IOSeekStart 0)
  assert "U8" (!(ok !(readU8IO stream)) == 255)
  assert "S8" (!(ok !(readS8IO stream)) == -128)
  assert "U16 BE" (!(ok !(readU16IO IOBigEndian stream)) == 0x1234)
  assert "U16 LE" (!(ok !(readU16IO IOLittleEndian stream)) == 0x1234)
  assert "S16 BE" (!(ok !(readS16IO IOBigEndian stream)) == -32768)
  assert "S16 LE" (!(ok !(readS16IO IOLittleEndian stream)) == -2)
  assert "U32 BE" (!(ok !(readU32IO IOBigEndian stream)) == 0x89abcdef)
  assert "U32 LE" (!(ok !(readU32IO IOLittleEndian stream)) == 0xffffffff)
  assert "S32 BE" (!(ok !(readS32IO IOBigEndian stream)) == -2147483648)
  assert "S32 LE" (!(ok !(readS32IO IOLittleEndian stream)) == -3)
  assert "U64 BE" (!(ok !(readU64IO IOBigEndian stream)) == 0xffffffffffffffff)
  assert "U64 LE" (!(ok !(readU64IO IOLittleEndian stream)) == 0x0102030405060708)
  assert "S64 BE" (!(ok !(readS64IO IOBigEndian stream)) == -9223372036854775808)
  assert "S64 LE" (!(ok !(readS64IO IOLittleEndian stream)) == -4)
  bad !(readU16IO IOBigEndian stream)
  _ <- ok !(seekIO stream IOSeekStart 0)
  bad !(withRemainingIO {a = ()} stream 57 (\_, _ => pure (Right ())))
  assert "limit preserves cursor" (!(ok !(tellIO stream)) == 0)
  ok !(withRemainingIO stream 58 $ \n, bytes => do
    assert "bounded contents count" (n == 58)
    pure (Right ()))
  assert "cursor after loading" (!(ok !(tellIO stream)) == 58)
  ok !(withRemainingIO stream 0 $ \n, _ => do
    assert "empty remainder" (n == 0)
    pure (Right ()))
  -- Force an actual reallocation rather than staying in SDL's initial chunk.
  withBytes 4096 $ \bytes => do
    ok !(writeExactIO stream bytes (fullIORange 4096))
    assert "growable memory" (!(ok !(getIOSize stream)) == 4154)
    pure (Right ())

||| Exercises file modes without leaving the test directory.
|||
fileChecks : String -> IO (Either SDLError ())
fileChecks path = do
  bad !(withFileIOStream {a = ()} "" IOReadFile (\_ => pure (Right ())))
  bad !(withFileIOStream {a = ()} (path ++ "\0extra") IOReadFile (\_ => pure (Right ())))
  bad !(withFileIOStream {a = ()} path IOReadFile (\_ => pure (Right ())))
  ok !(withFileIOStream path IOWriteFile $ \stream => do
    ok !(writeU32IO IOBigEndian stream 0x12345678)
    flushIO stream)
  ok !(withFileIOStream path IOAppendFile $ \stream =>
    writeU8IO stream 9)
  ok !(withFileIOStream path IOUpdateFile $ \stream => do
    assert "file size after append" (!(ok !(getIOSize stream)) == 5)
    assert "file read" (!(ok !(readU32IO IOBigEndian stream)) == 0x12345678)
    assert "appended byte" (!(ok !(readU8IO stream)) == 9)
    _ <- ok !(seekIO stream IOSeekStart 0)
    ok !(writeU8IO stream 42)
    pure (Right ()))
  bad !(withLoadedFileIO {a = ()} path 4 (\_, _ => pure (Right ())))
  ok !(withLoadedFileIO path 5 $ \n, _ => do
    assert "loaded file size" (n == 5)
    pure (Right ()))
  ok !(withBytes 4 $ \bytes => do
    ok !(writeByte bytes (FS FZ) 99)
    bad !(saveFileIO path bytes (MkIOByteRange 3 2))
    ok !(withFileIOStream path IOReadFile $ \stream => do
      assert "invalid save did not truncate" (!(ok !(getIOSize stream)) == 5)
      pure (Right ()))
    saveFileIO path bytes (MkIOByteRange 1 1))
  ok !(withFileIOStream path IOReadFile $ \stream => do
    assert "save truncates" (!(ok !(getIOSize stream)) == 1)
    assert "save slice" (!(ok !(readU8IO stream)) == 99)
    pure (Right ()))
  ok !(withFileIOStream path IOTruncateFile $ \stream => do
    assert "truncate mode size" (!(ok !(getIOSize stream)) == 0)
    writeU8IO stream 7)
  ok !(withFileIOStream path IOAppendUpdateFile $ \stream => do
    _ <- ok !(seekIO stream IOSeekStart 0)
    assert "append-update read" (!(ok !(readU8IO stream)) == 7)
    _ <- ok !(seekIO stream IOSeekEnd 0)
    writeU8IO stream 8)
  pure (Right ())

||| Runs hardware-independent stream checks and uses an isolated temporary directory.
|||
export
ioChecks : IO ()
ioChecks = do
  rangeChecks
  ok !fixedChecks
  ok !scalarChecks
  ok !(withBytes 0 $ \bytes => do
    bad !(withMemoryIOStream {a = ()} bytes (\_ => pure (Right ())))
    bad !(withConstMemoryIOStream {a = ()} bytes (\_ => pure (Right ())))
    pure (Right ()))
  pid <- getPID
  stamp <- time
  let directory = "sdl3-io-test-" ++ show pid ++ "-" ++ show stamp
  result <- createDir directory
  case result of
    Left err => die ("Could not create isolated I/O test directory: " ++ show err)
    Right () => do
      let path = directory ++ "/test.bin"
      tested <- fileChecks path
      removed <- removeFile path
      removeDir directory
      case removed of
        Left err => die ("Could not remove I/O test fixture: " ++ show err)
        Right () => ok tested
