module FilesystemChecks

import Data.List
import SDL3
import System
import System.Directory

%default covering

||| Extracts a successful result or fails the test.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Requires a structured filesystem error.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected filesystem failure"

||| Checks a filesystem assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: filesystem " ++ label)

||| Checks for a trailing native path separator.
|||
trailingSeparator : String -> Bool
trailingSeparator path = case reverse (unpack path) of
  '/' :: _ => True
  '\\' :: _ => True
  _ => False

||| Checks path validation and platform-local discovery without making user directories.
|||
discoveryChecks : IO ()
discoveryChecks = do
  assert "valid path" (validFilesystemPath "./assets/café.txt")
  assert "invalid empty path" (not (validFilesystemPath ""))
  assert "invalid NUL path" (not (validFilesystemPath "bad\0path"))
  assert "valid preference component" (validPreferenceComponent "Café Games")
  assert "invalid preference traversal" (not (validPreferenceComponent ".."))
  assert "invalid preference slash" (not (validPreferenceComponent "org/app"))
  assert "invalid preference backslash" (not (validPreferenceComponent "org\\app"))
  bad !(getPrefPath "" "Example")
  bad !(getPrefPath "Example" "..")
  bad !(getPrefPath "Example" "bad\0name")
  cwd <- ok !getCurrentDirectory
  assert "cwd separator" (trailingSeparator cwd)
  assert "cwd metadata" ((!(ok !(getPathInfo cwd))).kind == PathDirectory)
  base <- getBasePath
  case base of
    Left err => putStrLn ("SKIP: application base path unavailable: " ++ show err)
    Right path => assert "base separator" (trailingSeparator path)
  home <- getUserFolder FolderHome
  case home of
    Left err => putStrLn ("SKIP: user home folder unavailable: " ++ show err)
    Right path => assert "home separator" (trailingSeparator path)

||| Writes one binary fixture using Phase 6A.
|||
writeFixture : String -> Bits32 -> IO (Either SDLError ())
writeFixture path value =
  withFileIOStream path IOWriteFile $ \stream => writeU32IO IOBigEndian stream value

||| Tests directory traversal, callbacks, metadata, globbing and file mutations.
|||
fixtureChecks : String -> IO (Either SDLError ())
fixtureChecks root = do
  let sub = root ++ "/sub"
  let nested = sub ++ "/nested"
  let first = root ++ "/alpha.txt"
  let upper = root ++ "/BETA.TXT"
  let child = sub ++ "/leaf.bin"
  let renamed = root ++ "/copied.dat"
  let copied = root ++ "/copy.dat"
  let missing = root ++ "/missing.bin"
  ok !(createDirectory nested)
  ok !(createDirectory nested)
  assert "parent directories created" (!(ok !(pathExists sub)))
  assert "directory kind" ((!(ok !(getPathInfo nested))).kind == PathDirectory)
  ok !(removePath nested)
  assert "removed directory" (not !(ok !(pathExists nested)))
  bad !(getPathInfo missing)
  bad !(checkPathExists missing)
  assert "missing probe" (not !(ok !(pathExists missing)))
  bad !(getPathInfo "")
  bad !(pathExists (root ++ "\0ignored"))
  ok !(writeFixture first 0x12345678)
  ok !(writeFixture upper 0xabcdef01)
  ok !(writeFixture child 42)
  info <- ok !(getPathInfo first)
  assert "file metadata" (info.kind == PathFile && info.size == 4)
  ok !(checkPathExists first)
  bad !(createDirectory first)
  bad !(removePath root)
  bad !(removePath (root ++ "\0ignored"))
  bad !(copyFile first first)
  bad !(renamePath first first)
  bad !(copyFile first (copied ++ "\0ignored"))
  ok !(copyFile first copied)
  ok !(renamePath copied renamed)
  assert "rename source removed" (not !(ok !(pathExists copied)))
  ok !(withFileIOStream renamed IOReadFile $ \stream => do
    assert "copied contents" (!(ok !(readU32IO IOBigEndian stream)) == 0x12345678)
    pure (Right ()))
  -- Replacing an existing destination is SDL's contract.
  ok !(copyFile upper renamed)
  ok !(withFileIOStream renamed IOReadFile $ \stream => do
    assert "copy overwrites" (!(ok !(readU32IO IOBigEndian stream)) == 0xabcdef01)
    pure (Right ()))
  entries <- ok !(listDirectory root)
  let names = map name entries
  assert "enumerated immediate entries" (all (\n => elem n names) ["sub", "alpha.txt", "BETA.TXT", "copied.dat"])
  assert "nonrecursive enumeration" (not (elem "leaf.bin" names))
  assert "copied entry names" (all (trailingSeparator . directory) entries)
  for_ entries $ \entry => do
    assert "entry path resolves" (!(ok !(pathExists (directoryEntryPath entry))))
  stopped <- ok !(foldDirectory root (the Nat 0) $ \count, entry => do
    bad !shutdown
    _ <- ok !(getPathInfo (directoryEntryPath entry))
    pure (Right (StopDirectory (S count))))
  assert "early stop" (stopped.stopped && stopped.value == 1)
  counted <- ok !(foldDirectory root (the Nat 0) $ \count, _ =>
    pure (Right (ContinueDirectory (S count))))
  assert "complete fold" (not counted.stopped && counted.value == length entries)
  failed <- enumerateDirectory root (\_ => pure (Left (MkSDLError "test" "intentional enumeration failure")))
  case failed of
    Left err => assert "callback error retained" (err.operation == "test" && err.message == "intentional enumeration failure")
    Right _ => die "Expected enumeration callback failure"
  bad !(listDirectory missing)
  bad !(listDirectory "")
  -- An empty directory must distinguish successful enumeration from failure.
  ok !(createDirectory nested)
  empty <- ok !(listDirectory nested)
  assert "empty directory" (null empty)
  ok !(removePath nested)
  sensitive <- ok !(globDirectory root (Just "*.txt") GlobCaseSensitive)
  assert "case-sensitive glob" (sensitive == ["alpha.txt"])
  insensitive <- ok !(globDirectory root (Just "*.txt") GlobCaseInsensitive)
  assert "case-insensitive glob" (length insensitive == 2 && all (\n => elem n insensitive) ["alpha.txt", "BETA.TXT"])
  single <- ok !(globDirectory root (Just "alph?.txt") GlobCaseSensitive)
  assert "single-character wildcard" (single == ["alpha.txt"])
  relative <- ok !(globDirectory root (Just "sub/*.bin") GlobCaseSensitive)
  assert "nested glob" (relative == ["sub/leaf.bin"] || relative == ["sub\\leaf.bin"])
  allMatches <- ok !(globDirectory root Nothing GlobCaseSensitive)
  assert "unfiltered glob" (elem "alpha.txt" allMatches && elem "BETA.TXT" allMatches)
  none <- ok !(globDirectory root (Just "*.nomatch") GlobCaseSensitive)
  assert "no matches" (null none)
  _ <- ok !(globDirectoryWithin 0 root (Just "*.nomatch") GlobCaseSensitive)
  bad !(globDirectoryWithin 1 root (Just "*.txt") GlobCaseInsensitive)
  bad !(globDirectory root (Just "bad\0pattern") GlobCaseSensitive)
  bad !(globDirectory missing Nothing GlobCaseSensitive)
  -- Release the fixture using the new nonrecursive filesystem API.
  ok !(removePath renamed)
  ok !(removePath child)
  ok !(removePath first)
  ok !(removePath upper)
  ok !(removePath sub)
  ok !(removePath root)
  assert "fixture removed" (not !(ok !(pathExists root)))
  pure (Right ())

||| Runs independent filesystem checks inside a newly created test directory.
|||
export
filesystemChecks : IO ()
filesystemChecks = do
  discoveryChecks
  pid <- getPID
  stamp <- time
  let root = "sdl3-filesystem-test-" ++ show pid ++ "-" ++ show stamp
  result <- createDir root
  case result of
    Left err => die ("Could not create isolated filesystem fixture: " ++ show err)
    Right () => ok !(fixtureChecks root)
