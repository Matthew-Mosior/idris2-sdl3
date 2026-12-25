module StorageChecks

import Data.Fin
import SDL3
import System
import System.Directory

%default covering

||| Extracts a successful result or terminates the test.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Requires a returned storage error.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected storage failure"

||| Checks a storage assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: storage " ++ label)

||| Exercises exact transfer, bounded allocation and directory APIs.
|||
writeChecks : Storage StorageReadWrite -> IO (Either SDLError ())
writeChecks storage = do
  assert "file storage ready" (!(ok !(storageReady storage)))
  bad !shutdown
  _ <- ok !(getStorageSpaceRemaining storage)
  ok !(createStorageDirectory storage "saves")
  bad !(createStorageDirectory storage "")
  bad !(removeStoragePath storage "")
  bad !(removeStoragePath storage "../escape")
  ok !(withBytes 4 $ \buffer => do
    ok !(writeByte buffer FZ 0x12)
    ok !(writeByte buffer (FS FZ) 0x34)
    ok !(writeByte buffer (FS (FS FZ)) 0x00)
    ok !(writeByte buffer (FS (FS (FS FZ))) 0xff)
    writeStorageFile storage "saves/slot.bin" buffer)
  ok !(withBytes 0 (writeStorageFile storage "empty.bin"))
  assert "zero length" (!(ok !(getStorageFileSize storage "empty.bin")) == 0)
  assert "size" (!(ok !(getStorageFileSize storage "saves/slot.bin")) == 4)
  info <- ok !(getStoragePathInfo storage "saves/slot.bin")
  assert "metadata" (info.kind == PathFile && info.size == 4)
  assert "directory metadata" ((!(ok !(getStoragePathInfo storage "saves"))).kind == PathDirectory)
  assert "path exists" (!(ok !(storagePathExists storage "saves/slot.bin")))
  assert "missing path" (not !(ok !(storagePathExists storage "missing")))
  bad !(checkStoragePathExists storage "missing")
  bad !(getStorageFileSize storage "../escape")
  bad !(getStorageFileSize storage "saves/./slot.bin")
  bad !(getStorageFileSize storage "saves/slot.bin\0ignored")
  bad !(getStorageFileSize storage "")
  bad !(getStorageFileSize storage "missing")
  bad !(withBytes 3 (readStorageFile storage "saves/slot.bin"))
  bad !(withStorageFileBytes {a = ()} 3 storage "saves/slot.bin" (\_, _ => die "Bounded read invoked callback"))
  ok !(withStorageFileBytes 0 storage "empty.bin" $ \n, _ => do
    assert "bounded empty" (n == 0)
    pure (Right ()))
  ok !(withBytes 4 $ \buffer => do
    ok !(readStorageFile storage "saves/slot.bin" buffer)
    a <- ok !(readByte buffer FZ)
    b <- ok !(readByte buffer (FS FZ))
    c <- ok !(readByte buffer (FS (FS FZ)))
    d <- ok !(readByte buffer (FS (FS (FS FZ))))
    assert "exact bytes" ([a,b,c,d] == [0x12,0x34,0,0xff])
    pure (Right ()))
  ok !(copyStorageFile storage "saves/slot.bin" "saves/copy.bin")
  ok !(renameStoragePath storage "saves/copy.bin" "saves/BACKUP.BIN")
  bad !(copyStorageFile storage "saves/slot.bin" "saves/slot.bin")
  bad !(renameStoragePath storage "saves/slot.bin" "saves/slot.bin")
  entries <- ok !(listStorageDirectory storage "")
  assert "root entries" (length entries == 2 && all (\x => elem x (map name entries)) ["saves","empty.bin"])
  assert "root callback path" (all (\x => x.directory == "") entries)
  nested <- ok !(listStorageDirectory storage "saves")
  assert "nested callback paths" (all (\x => x.directory == "saves/") nested)
  stopped <- ok !(foldStorageDirectory storage "saves" (the Nat 0) $ \count, _ => do
    bad !shutdown
    pure (Right (StopDirectory (S count))))
  assert "early stop" (stopped.stopped && stopped.value == 1)
  error <- enumerateStorageDirectory storage "saves" (\_ =>
    pure (Left (MkSDLError "test" "storage callback failed")))
  case error of
    Left err => assert "callback failure" (err.operation == "test" && err.message == "storage callback failed")
    Right _ => die "Expected storage callback failure"
  matches <- ok !(globStorageDirectory storage "saves" (Just "*.bin") GlobCaseSensitive)
  assert "case-sensitive glob" (length matches == 1)
  matches <- ok !(globStorageDirectory storage "saves" (Just "*.bin") GlobCaseInsensitive)
  assert "case-insensitive glob" (length matches == 2)
  nestedMatches <- ok !(globStorageDirectory storage "" (Just "saves/*.bin") GlobCaseInsensitive)
  assert "nested glob" (length nestedMatches == 2)
  none <- ok !(globStorageDirectoryWithin 0 storage "" (Just "*.nomatch") GlobCaseSensitive)
  assert "no matches" (null none)
  bad !(globStorageDirectoryWithin 1 storage "saves" (Just "*.bin") GlobCaseInsensitive)
  bad !(globStorageDirectory storage "" (Just "../*") GlobCaseSensitive)
  bad !(listStorageDirectory storage "missing")
  pure (Right ())

||| Reopens storage and verifies data survives closing and reopening.
|||
readChecks : Storage StorageReadOnly -> IO (Either SDLError ())
readChecks storage = do
  assert "title storage ready" (!(ok !(storageReady storage)))
  assert "persistent title read" (!(ok !(getStorageFileSize storage "saves/slot.bin")) == 4)
  ok !(withBytes 4 $ \buffer => do
    ok !(readStorageFile storage "saves/slot.bin" buffer)
    assert "persistent content" (!(ok !(readByte buffer FZ)) == 0x12)
    pure (Right ()))
  escaped <- the (IO (n : Nat ** ByteBuffer n)) (ok !(withStorageFileBytes 4 storage "saves/slot.bin" $ \n, buffer =>
    pure (Right (n ** buffer))))
  case escaped of
    (_ ** buffer) => bad !(unsafeWithBufferPtr "closed storage buffer" buffer (\_ => pure (Right ())))
  pure (Right ())

||| Runs storage tests against isolated file and title containers.
|||
export
storageChecks : IO ()
storageChecks = do
  assert "valid root" (validStoragePath "")
  assert "valid path" (validStorageEntryPath "saves/café.bin")
  assert "invalid paths" (all (not . validStoragePath) ["/root", "saves/", "saves//file", ".", "..", "a/../b", "a/./b", "a\\b", "C:drive", "a\0b"])
  bad !(withFileStorage "" (\_ => pure (Right ())))
  bad !(withTitleStorage (Just "") Nothing (\_ => pure (Right ())))
  bad !(withUserStorage "bad/org" "app" Nothing (\_ => pure (Right ())))
  props <- ok !(withProperties (\p => pure (Right p)))
  bad !(withTitleStorage Nothing (Just props) (\_ => pure (Right ())))
  pid <- getPID
  stamp <- time
  let root = "sdl3-storage-test-" ++ show pid ++ "-" ++ show stamp
  created <- createDir root
  case created of
    Left err => die ("Could not create storage fixture: " ++ show err)
    Right () => pure ()
  escaped <- ok !(withFileStorage root $ \storage => do
    ok !(writeChecks storage)
    pure (Right storage))
  bad !(storageReady escaped)
  bad !(getStorageFileSize escaped "empty.bin")
  bad !(withFileStorage {a = ()} root (\_ => pure (Left (MkSDLError "test" "intentional"))))
  ok !(withProperties $ \p => withTitleStorage (Just root) (Just p) readChecks)
  ok !(withFileStorage root $ \storage => do
    assert "reopen persistence" (!(ok !(getStorageFileSize storage "saves/BACKUP.BIN")) == 4)
    ok !(removeStoragePath storage "saves/BACKUP.BIN")
    ok !(removeStoragePath storage "saves/slot.bin")
    ok !(removeStoragePath storage "empty.bin")
    ok !(removeStoragePath storage "saves")
    entries <- ok !(listStorageDirectory storage "")
    assert "empty container" (null entries)
    pure (Right ()))
  ok !(removePath root)
