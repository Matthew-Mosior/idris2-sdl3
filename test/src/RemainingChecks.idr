module RemainingChecks

import Data.Fin
import SDL3
import System

%default covering

||| Extracts a successful test result.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Requires a returned diagnostic.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected remaining API error"

||| Checks a labeled integration assertion.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: remaining API " ++ label)

||| Checks epoch, leap-day, explicit UTC offset and invalid calendar fields.
|||
timeChecks : IO ()
timeChecks = do
  zero <- ok !(timeToCalendar CalendarUTC (MkWallTime 0))
  assert "epoch" (zero.year == 1970 && zero.month == 1 && zero.day == 1 && zero.dayOfWeek == 4)
  assert "epoch round trip" (!(ok !(calendarToTime zero)) == MkWallTime 0)
  before <- ok !(timeToCalendar CalendarUTC (MkWallTime (-1000000000)))
  assert "signed pre-epoch" (before.year == 1969 && before.month == 12 && before.day == 31 && before.second == 59)
  assert "pre-epoch round trip" (!(ok !(calendarToTime before)) == MkWallTime (-1000000000))
  fraction <- ok !(timeToCalendar CalendarUTC (MkWallTime (-1)))
  assert "negative fractional time" (fraction.year == 1969 && fraction.second == 59 && fraction.nanosecond == 999999999)
  assert "negative fractional round trip" (!(ok !(calendarToTime fraction)) == MkWallTime (-1))
  offset <- ok !(calendarToTime (MkCalendarTime 1970 1 1 1 0 0 123 0 3600))
  assert "explicit UTC offset" (offset == MkWallTime 123)
  assert "leap year" (!(ok !(daysInMonth 2000 2)) == 29)
  assert "century year" (!(ok !(daysInMonth 1900 2)) == 28)
  assert "day of year" (!(ok !(calendarDayOfYear 2000 2 29)) == 59)
  assert "day of week" (!(ok !(calendarDayOfWeek 1970 1 1)) == 4)
  bad !(calendarDayOfYear 1900 2 29)
  bad !(daysInMonth 2024 13)
  bad !(calendarToTime (MkCalendarTime 2262 12 31 0 0 0 0 0 0))
  bad !(calendarToTime (MkCalendarTime 1970 1 1 24 0 0 0 0 0))
  now <- ok !getCurrentTime
  assert "realtime clock" (now.nanoseconds > 0)
  _ <- ok !(timeToCalendar CalendarLocal now)
  prefs <- getDateTimePreferences
  case prefs of
    Left err => putStrLn ("SKIP: date/time preferences unavailable: " ++ show err)
    Right _ => pure ()

||| Checks environment mutation, listing limits and scoped invalidation.
|||
environmentChecks : IO ()
environmentChecks = do
  saved <- ok !(withEnvironment EmptyEnvironment $ \env => do
    assert "empty environment" (null !(ok !(environmentVariables env)))
    assert "missing variable" (!(ok !(getEnvironmentVariable env "IDRIS_SDL3_TEST")) == Nothing)
    ok !(setEnvironmentVariable env "IDRIS_SDL3_TEST" "" True)
    assert "empty is present" (!(ok !(getEnvironmentVariable env "IDRIS_SDL3_TEST")) == Just "")
    ok !(setEnvironmentVariable env "IDRIS_SDL3_TEST" "ignored" False)
    assert "overwrite false" (!(ok !(getEnvironmentVariable env "IDRIS_SDL3_TEST")) == Just "")
    ok !(setEnvironmentVariable env "IDRIS_SDL3_TEST" "a=b café" True)
    entries <- ok !(environmentVariablesWithin env 1)
    assert "copied assignment" (entries == ["IDRIS_SDL3_TEST=a=b café"])
    bad !(environmentVariablesWithin env 0)
    bad !(setEnvironmentVariable env "A=B" "bad" True)
    bad !(setEnvironmentVariable env "A" "bad\0value" True)
    ok !(unsetEnvironmentVariable env "IDRIS_SDL3_TEST")
    assert "unset" (!(ok !(getEnvironmentVariable env "IDRIS_SDL3_TEST")) == Nothing)
    pure (Right env))
  bad !(getEnvironmentVariable saved "IDRIS_SDL3_TEST")
  bad !(withEnvironment {a = ()} EmptyEnvironment (\_ => pure (Left (MkSDLError "test" "intentional"))))

||| Checks direct subprocess launch and private environment passing on POSIX.
||| The fixed shell script is test data, not interpolation of user input.
|||
processChecks : IO ()
processChecks = do
  bad !(withProcess "" [] Nothing (\_ => pure (the (Either SDLError ()) (Right ()))))
  bad !(withProcess "bad\0path" [] Nothing (\_ => pure (the (Either SDLError ()) (Right ()))))
  platform <- ok !getPlatformName
  if platform == "Linux" || platform == "macOS" then do
    handle <- ok !(withProcess "/bin/sh" ["-c", "exit 7"] Nothing $ \child => do
      status <- ok !(pollProcess child)
      case status of
        ProcessRunning => pure ()
        ProcessExited code => assert "early status" (code == 7)
      assert "exit status" (!(ok !(waitProcess child)) == 7)
      assert "repeat wait" (!(ok !(waitProcess child)) == 7)
      pure (Right child))
    bad !(pollProcess handle)
    ok !(withEnvironment EmptyEnvironment $ \env => do
      ok !(setEnvironmentVariable env "IDRIS_SDL3_TEST" "literal value" True)
      withProcess "/bin/sh" ["-c", "test \"$IDRIS_SDL3_TEST\" = \"literal value\""] (Just env) $ \child => do
        assert "private process environment" (!(ok !(waitProcess child)) == 0)
        pure (the (Either SDLError ()) (Right ())))
     else putStrLn "SKIP: POSIX process fixture on this platform"

||| Tests deterministic state and known checksums over capacity-checked ranges.
|||
utilityChecks : IO ()
utilityChecks = do
  state <- ok !(randomBits (MkRandomState 12345))
  again <- ok !(randomBits (MkRandomState 12345))
  assert "explicit state deterministic" (state.randomValue == again.randomValue && state.nextState.seed == again.nextState.seed)
  step <- ok !(randomBelow state.nextState 17)
  assert "bounded random" (step.randomValue < 17)
  assert "unit random bound" ((!(ok !(randomBelow state.nextState 1))).randomValue == 0)
  bad !(randomBelow state.nextState 0)
  bad !(randomBelow state.nextState 2147483648)
  guid <- ok !(parseGUID "00112233445566778899AABBCCDDEEFF")
  assert "GUID normalization" (guidString guid == "00112233445566778899aabbccddeeff")
  _ <- ok !(joystickGUIDInfo guid)
  bad !(parseGUID "abc")
  bad !(parseGUID "00112233445566778899aabbccddeefg")
  bad !(withSharedObject "" (\_ => pure (the (Either SDLError ()) (Right ()))))
  let missing : IO (Either SDLError ()) = withSharedObject "/idris-sdl3-test-nonexistent/never-load" (\_ => pure (Right ()))
  bad !missing
  buffer <- ok !(withBytes 9 $ \buffer => do
    ok !(writeByte buffer FZ 49)
    ok !(writeByte buffer (FS FZ) 50)
    ok !(writeByte buffer (FS (FS FZ)) 51)
    ok !(writeByte buffer (FS (FS (FS FZ))) 52)
    ok !(writeByte buffer (FS (FS (FS (FS FZ)))) 53)
    ok !(writeByte buffer (FS (FS (FS (FS (FS FZ))))) 54)
    ok !(writeByte buffer (FS (FS (FS (FS (FS (FS FZ)))))) 55)
    ok !(writeByte buffer (FS (FS (FS (FS (FS (FS (FS FZ))))))) 56)
    ok !(writeByte buffer (FS (FS (FS (FS (FS (FS (FS (FS FZ)))))))) 57)
    whole32 <- ok !(crc32 0 buffer (fullIORange 9))
    assert "CRC32 known vector" (whole32 == 0xcbf43926)
    first <- ok !(crc32 0 buffer (MkIOByteRange 0 4))
    assert "CRC32 incremental" (!(ok !(crc32 first buffer (MkIOByteRange 4 5))) == whole32)
    whole16 <- ok !(crc16 0 buffer (fullIORange 9))
    partial16 <- ok !(crc16 0 buffer (MkIOByteRange 0 4))
    assert "CRC16 incremental" (!(ok !(crc16 partial16 buffer (MkIOByteRange 4 5))) == whole16)
    assert "zero length CRC" (!(ok !(crc32 whole32 buffer (MkIOByteRange 9 0))) == whole32)
    hash <- ok !(murmur3 7 buffer (fullIORange 9))
    assert "Murmur deterministic" (!(ok !(murmur3 7 buffer (fullIORange 9))) == hash)
    bad !(crc32 0 buffer (MkIOByteRange 8 2))
    pure (Right buffer))
  bad !(crc32 0 buffer (fullIORange 9))

||| Exercises uninitialized and enumerating camera APIs without opening or recording.
|||
cameraChecks : IO ()
cameraChecks = do
  _ <- ok !cameraDrivers
  bad !getCameras
  result <- withSDL [Camera] $ do
    found <- getCameras
    case found of
      Left err => putStrLn ("SKIP: camera enumeration: " ++ show err)
      Right ids => do
        assert "bounded camera list" (length ids <= 256)
        if null ids then pure () else bad !(getCamerasWithin 0)
    bad !(getCamerasWithin 4097)
    pure (the (Either SDLError ()) (Right ()))
  case result of
    Left err => putStrLn ("SKIP: camera subsystem: " ++ show err)
    Right () => pure ()
  bad !(hasClipboardMIME "")
  bad !(clipboardMIMETypesWithin 4097)
  bad !(withClipboardData "bad\0mime" 16 (\_, _ => pure (the (Either SDLError ()) (Right ()))))

||| Executes device-independent Phase 7E checks.
|||
export
remainingChecks : IO ()
remainingChecks = do
  timeChecks
  environmentChecks
  processChecks
  utilityChecks
  cameraChecks
