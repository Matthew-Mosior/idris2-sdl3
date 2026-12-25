module SDL3.App

import SDL3.Raw
import SDL3.Error
import SDL3.Version
import SDL3.Internal.Memory

%default total

||| Checks the SDL main-thread identity.
|||
export
isMainThread : IO Bool
isMainThread = (/= 0) <$> primIO prim__isMainThread

||| Rejects operations performed away from the SDL main thread.
|||
export
requireMainThread : String -> IO (Either SDLError ())
requireMainThread op = do
  main <- isMainThread
  pure (if main then Right () else Left (MkSDLError op "SDL main thread required"))

||| Prepares a desktop entry point. Call once from the process initial thread before initialization.
|||
export
prepareMain : IO (Either SDLError ())
prepareMain = do
  version <- requireRuntime
  case version of
    Left err => pure (Left err)
    Right () => do
      primIO prim__setMainReady
      requireMainThread "SDL_SetMainReady"

||| Sets the application name, version and identifier.
|||
export
setAppMetadata : String -> String -> String -> IO (Either SDLError ())
setAppMetadata name version identifier =
  if all validCString [name, version, identifier]
     then check "SDL_SetAppMetadata" (prim__setMetadata name version identifier)
     else pure (Left (MkSDLError "SDL_SetAppMetadata" "Metadata contains a NUL byte"))

||| Sets one application metadata property.
|||
export
setAppMetadataProperty : String -> String -> IO (Either SDLError ())
setAppMetadataProperty name value =
  if validCName name && validCString value
     then check "SDL_SetAppMetadataProperty" (prim__setMetadataProperty name value)
     else pure (Left (MkSDLError "SDL_SetAppMetadataProperty" "Invalid metadata name or value"))

||| Copies an application metadata property if present.
|||
export
getAppMetadataProperty : String -> IO (Maybe String)
getAppMetadataProperty name =
  if validCName name then primIO (prim__getMetadataProperty name) >>= takeString
     else pure Nothing

||| Named application metadata keys resolved through SDL's native constants.
|||
public export
data AppMetadataKey = AppName | AppVersion | AppIdentifier | AppCreator
                    | AppCopyright | AppURL | AppType

||| Maps a typed metadata key to a stable shim selector.
|||
metadataTag : AppMetadataKey -> Bits32
metadataTag AppName = 0
metadataTag AppVersion = 1
metadataTag AppIdentifier = 2
metadataTag AppCreator = 3
metadataTag AppCopyright = 4
metadataTag AppURL = 5
metadataTag AppType = 6

||| Sets or clears metadata on the main thread. Set it before initializing SDL.
||| Nothing removes a property rather than storing an empty string.
|||
export
setApplicationMetadata : AppMetadataKey -> Maybe String -> IO (Either SDLError ())
setApplicationMetadata key value = do
  main <- requireMainThread "SDL_SetAppMetadataProperty"
  case main of
    Left err => pure (Left err)
    Right () => case value of
      Nothing => check "SDL_SetAppMetadataProperty" (prim__appMetadataSet (metadataTag key) "" 0)
      Just text =>
        if elem '\0' (unpack text)
           then pure (Left (MkSDLError "SDL_SetAppMetadataProperty" "Metadata contains a NUL byte"))
           else check "SDL_SetAppMetadataProperty" (prim__appMetadataSet (metadataTag key) text 1)

||| Copies a named metadata value on the main thread.
||| Do not concurrently replace metadata through the raw APIs.
|||
export
getApplicationMetadata : AppMetadataKey -> IO (Either SDLError (Maybe String))
getApplicationMetadata key = do
  main <- requireMainThread "SDL_GetAppMetadataProperty"
  case main of
    Left err => pure (Left err)
    Right () => do
      copied <- primIO (prim__appMetadataGet (metadataTag key)) >>= takeString
      case copied of
        Just value => pure (Right (Just value))
        Nothing => do
          diagnostic <- getError
          if diagnostic == "" then pure (Right Nothing)
             else pure (Left (MkSDLError "SDL_GetAppMetadataProperty" diagnostic))
