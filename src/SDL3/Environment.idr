module SDL3.Environment

import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Memory
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Platform
import SDL3.Raw

%default total

||| A private environment whose aliases are invalidated at scope exit.
|||
export
data Environment : Type where
  MkEnvironment : Resource AnyPtr -> Environment

||| Empty environments are independent of the C runtime environment.
||| Inherited environments copy the C runtime variables at creation.
|||
public export
data EnvironmentSource = EmptyEnvironment | InheritEnvironment

||| Valid SDL environment variable name, with no NUL or equals sign.
|||
public export
validEnvironmentName : String -> Bool
validEnvironmentName name = name /= "" && not (elem '\0' (unpack name)) && not (elem '=' (unpack name))

||| Creates a private environment. Do not concurrently modify the C runtime
||| environment through foreign APIs while inheriting it.
|||
export
withEnvironment : EnvironmentSource -> (Environment -> IO (Either SDLError a)) -> IO (Either SDLError a)
withEnvironment source action = withResource
  (openNative "SDL_CreateEnvironment" (prim__environmentCreate (case source of EmptyEnvironment => 0; InheritEnvironment => 1)))
  (\p => primIO (prim__environmentDestroy p))
  (action . MkEnvironment)

||| Explicit interop for native calls that synchronously borrow the environment.
||| Never retain the pointer or destroy the environment.
|||
export
unsafeWithEnvironmentPtr : String -> Environment -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithEnvironmentPtr op (MkEnvironment resource) = useResource op resource

||| Copies a value, distinguishing an absent variable from an empty value.
|||
export
getEnvironmentVariable : Environment -> String -> IO (Either SDLError (Maybe String))
getEnvironmentVariable env name =
  if not (validEnvironmentName name) then pure (Left (MkSDLError "environment" "Invalid variable name"))
     else unsafeWithEnvironmentPtr "SDL_GetEnvironmentVariable" env $ \ptr => do
       result <- primIO (prim__environmentGet ptr name) >>= takeString
       case result of
         Just value => pure (Right (Just value))
         Nothing => do
           diagnostic <- getError
           if diagnostic == "" then pure (Right Nothing)
              else pure (Left (MkSDLError "SDL_GetEnvironmentVariable" diagnostic))

||| Changes a variable in a private environment. False preserves existing values.
|||
export
setEnvironmentVariable : Environment -> String -> String -> Bool -> IO (Either SDLError ())
setEnvironmentVariable env name value overwrite =
  if not (validEnvironmentName name && validPlatformText value)
     then pure (Left (MkSDLError "environment" "Invalid variable name or value"))
     else unsafeWithEnvironmentPtr "SDL_SetEnvironmentVariable" env $ \ptr =>
       check "SDL_SetEnvironmentVariable" (prim__environmentSet ptr name value (if overwrite then 1 else 0))

||| Removes a variable from a private environment.
|||
export
unsetEnvironmentVariable : Environment -> String -> IO (Either SDLError ())
unsetEnvironmentVariable env name =
  if not (validEnvironmentName name)
     then pure (Left (MkSDLError "environment" "Invalid variable name"))
     else unsafeWithEnvironmentPtr "SDL_UnsetEnvironmentVariable" env $ \ptr =>
       check "SDL_UnsetEnvironmentVariable" (prim__environmentUnset ptr name)

||| Copies variable=value strings without parsing platform-specific names.
||| The limit bounds the entry count, not the byte size of SDL's native allocation.
|||
export
environmentVariablesWithin : Environment -> Nat -> IO (Either SDLError (List String))
environmentVariablesWithin env maximum =
  if maximum > 4096 then pure (Left (MkSDLError "environment" "Entry limit exceeds 4096"))
     else unsafeWithEnvironmentPtr "SDL_GetEnvironmentVariables" env $ \ptr =>
       withResource (openNative "SDL_GetEnvironmentVariables" (prim__environmentList ptr (cast maximum)))
         (\p => primIO (prim__environmentListFree p))
         (\resource => useResource "environment listing" resource $ \list => do
           count <- primIO (prim__environmentListCount list)
           collectChecked (cast count) 0 $ \i =>
             checkedString "environment entry" (prim__environmentListAt list i))

||| Copies an environment listing within the default count bound.
|||
export
environmentVariables : Environment -> IO (Either SDLError (List String))
environmentVariables env = environmentVariablesWithin env 1024
