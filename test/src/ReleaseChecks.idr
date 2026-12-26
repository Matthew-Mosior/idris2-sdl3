module ReleaseChecks

import Data.Fin
import Data.IORef
import SDL3
import SDL3.Raw
import System

%default covering

||| Extracts a successful result or fails the release test.
|||
ok : Either SDLError a -> IO a
ok (Right value) = pure value
ok (Left err) = die (show err)

||| Requires an explicit failure.
|||
bad : Either SDLError a -> IO ()
bad (Left _) = pure ()
bad (Right _) = die "Expected release regression failure"

||| Tests a labeled invariant.
|||
assert : String -> Bool -> IO ()
assert _ True = pure ()
assert label False = die ("FAILED: release " ++ label)

||| Checks compatibility independent of the installed SDL patch level.
|||
versionChecks : IO ()
versionChecks = do
  assert "package version" (bindingPackageVersion /= "" && bindingPackageVersion == generatedPackageVersion)
  let expectedLabel = if bindingPackageVersion == "0.99.0" then "1.0.0-rc.1" else bindingPackageVersion
  assert "release label" (bindingRelease == expectedLabel)
  assert "minimum SDL" (show minimumSDLVersion == "3.4.0")
  identity <- loadedNativeABI
  assert "native identity" (identity == expectedNativeABI)
  ok (validateNativeABI identity)
  bad (validateNativeABI (identity + 1))
  ok (validateRuntimeVersions 3004000 3004000)
  ok (validateRuntimeVersions 3004000 3004018)
  bad (validateRuntimeVersions 3003000 3004000)
  bad (validateRuntimeVersions 3004000 3003999)
  bad (validateRuntimeVersions 3004001 3004000)
  bad (validateRuntimeVersions 3004000 4000000)
  ok !requireRuntime

||| Checks fresh diagnostics and rejection before C string truncation.
|||
inputChecks : IO ()
inputChecks = do
  setError "old error"
  result <- check "probe" (toPrim (pure (the Bits32 0)))
  case result of
    Left err => assert "no stale diagnostic" (err.message == "SDL reported failure without a diagnostic")
    Right () => die "Expected probe failure"
  result <- check "literal" (prim__setError "fresh %s")
  case result of
    Left err => assert "literal diagnostic" (err.message == "fresh %s")
    Right () => die "Expected SDL_SetError failure"
  ok !(withProperties $ \props => do
    ok !(setStringProperty props "name" "original")
    bad !(setStringProperty props "name" "bad\0value")
    bad !(setStringProperty props "name\0suffix" "bad")
    bad !(getStringProperty props "name\0suffix")
    bad !(hasProperty props "")
    bad !(clearProperty props "name\0suffix")
    assert "preserved original" (!(ok !(getStringProperty props "name")) == Just "original")
    setError "old error"
    assert "missing is not stale failure" (!(ok !(getStringProperty props "missing")) == Nothing)
    ok !(setFloatProperty props "float" 1.25)
    bad !(setFloatProperty props "float" 1.0e100)
    bad !(getFloatProperty props "float" 1.0e100)
    assert "preserved finite float" (!(ok !(getFloatProperty props "float" 0)) == 1.25)
    pure (Right ()))
  bad !(setHint "bad\0hint" "value")
  bad !(setHint "IDRIS_SDL3_RC" "bad\0value")
  assert "invalid hint lookup" (!(getHint "") == Nothing)
  bad !(setAppMetadata "bad\0name" "1" "org.idris.sdl3")
  bad !(setAppMetadataProperty "" "value")
  bad !(withWindow (MkWindowConfig "bad\0title" (MkSize 10 10) []) (\_ => pure (Right ())))
  bad !(withBMPSurface "bad\0path" (\_ => pure (Right ())))
  bad !(withWAV "" (\_ => pure (Right ())))

||| Checks alias invalidation and nested reference release on returned errors.
|||
scopeChecks : IO ()
scopeChecks = do
  alias <- newIORef (the (Maybe (ByteBuffer 1)) Nothing)
  bad !(withBytes 1 $ \buffer => do
    writeIORef alias (Just buffer)
    pure (the (Either SDLError ()) (Left (MkSDLError "test" "intentional"))))
  case !(readIORef alias) of
    Nothing => die "Expected saved byte buffer"
    Just buffer => bad !(readByte buffer FZ)
  ok !(withBytes 0 (\_ => pure (Right ())))
  bad !(withBytes 18446744073709551616 (\_ => pure (Right ())))
  baseline <- initialized [Events]
  ok !(withSDL [Events, Events] $ do
    outer <- initialized [Events]
    assert "outer reference" (outer /= 0)
    bad !(withSDL [Events] $ do
      bad !shutdown
      pure (the (Either SDLError ()) (Left (MkSDLError "test" "intentional"))))
    assert "nested reference release" (!(initialized [Events]) == outer)
    bad !shutdown
    pure (Right ()))
  assert "outer reference release" (!(initialized [Events]) == baseline)
  assert "scope balance" (!(primIO prim__canShutdown) /= 0)

||| Executes release-specific regression checks.
|||
export
releaseChecks : IO ()
releaseChecks = do
  versionChecks
  inputChecks
  scopeChecks
