module SDL3.Version

import SDL3.Raw
import SDL3.Internal.Memory
import SDL3.Error

%default total

||| A semantic SDL version.
|||
public export
record Version where
  constructor MkVersion
  major : Bits32
  minor : Bits32
  patch : Bits32

public export
Show Version where
  show v = show v.major ++ "." ++ show v.minor ++ "." ++ show v.patch

||| Decodes SDL’s integer version representation.
|||
export
decodeVersion : Bits32 -> Version
decodeVersion n = MkVersion (n `div` 1000000) ((n `div` 1000) `mod` 1000) (n `mod` 1000)

||| Returns the SDL header version.
|||
export
compiledVersion : IO Version
compiledVersion = decodeVersion <$> primIO prim__compiledVersion

||| Returns the linked SDL version.
|||
export
runtimeVersion : IO Version
runtimeVersion = decodeVersion <$> primIO prim__runtimeVersion

||| Returns the linked revision, if a copy could be allocated.
|||
export
revision : IO (Maybe String)
revision = primIO prim__revision >>= takeString

||| Human-readable binding release label, independent of Pack's numeric version.
|||
export
bindingRelease : String
bindingRelease = generatedReleaseLabel

||| Numeric package version used by Idris2 and Pack.
|||
export
bindingPackageVersion : String
bindingPackageVersion = generatedPackageVersion

||| The minimum SDL version supported by this release.
|||
export
minimumSDLVersion : Version
minimumSDLVersion = decodeVersion generatedMinimumSDLVersion

||| Identity of the shim expected by the generated Idris bindings.
|||
export
expectedNativeABI : Bits64
expectedNativeABI = expectedShimABIFingerprint

||| Reads the identity of the currently loaded native shim.
|||
export
loadedNativeABI : IO Bits64
loadedNativeABI = primIO prim__shimABIFingerprint

||| Checks the generated shim identity without performing native operations.
|||
export
validateNativeABI : Bits64 -> Either SDLError ()
validateNativeABI actual =
  if actual == expectedNativeABI then Right ()
     else Left (MkSDLError "SDL3 native ABI" "Binding and native shim differ. Reinstall sdl3 and rebuild the application")

||| Checks encoded header and linked SDL versions.
||| SDL patch releases need not be forwards-compatible with newer headers.
|||
export
validateRuntimeVersions : Bits32 -> Bits32 -> Either SDLError ()
validateRuntimeVersions headers runtime =
  if headers < generatedMinimumSDLVersion || headers >= generatedMaximumSDLVersion
     then Left (MkSDLError "SDL_VERSION" "SDL headers must be 3.4.0 or later in major version 3")
     else if runtime < generatedMinimumSDLVersion || runtime >= generatedMaximumSDLVersion
       then Left (MkSDLError "SDL_GetVersion" "SDL 3.4.0 or later in major version 3 is required")
       else if runtime < headers
         then Left (MkSDLError "SDL_GetVersion"
                      ("Linked SDL " ++ show (decodeVersion runtime) ++
                       " is older than build headers " ++ show (decodeVersion headers)))
         else Right ()

||| Checks the native shim and SDL runtime compatibility before initialization.
||| A missing native symbol can fail in the dynamic loader before this check runs.
|||
export
requireRuntime : IO (Either SDLError ())
requireRuntime = do
  abi <- loadedNativeABI
  case validateNativeABI abi of
    Left err => pure (Left err)
    Right () => do
      headers <- primIO prim__compiledVersion
      runtime <- primIO prim__runtimeVersion
      pure (validateRuntimeVersions headers runtime)
