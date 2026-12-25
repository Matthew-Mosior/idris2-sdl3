module SDL3.Properties

import SDL3.Raw
import SDL3.Error
import SDL3.Internal.Memory
import SDL3.Internal.Resource

%default total

||| An owned property group with shared lifetime validation.
|||
export
data Properties : Type where
  MkProperties : Resource Bits32 -> Properties

||| The type of a named SDL property.
|||
public export
data PropertyType = Missing | Pointer | Text | Number | Floating | Boolean

||| Allocates an owned property group.
|||
private
acquire : IO (Either SDLError Bits32)
acquire = do
  value <- primIO prim__createProperties
  if value == 0 then Left <$> failure "SDL_CreateProperties" else pure (Right value)

||| Creates a property group and invalidates all aliases before destruction.
|||
export
withProperties : (Properties -> IO (Either SDLError a)) -> IO (Either SDLError a)
withProperties action = withResource acquire (\id => primIO (prim__destroyProperties id)) (action . MkProperties)

||| Checks names before accessing a live resource, preventing C string truncation.
|||
withPropertyName : String -> Resource Bits32 -> String ->
                   (Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
withPropertyName op resource name action =
  if validCName name then useResource op resource action
     else pure (Left (MkSDLError op "Invalid property name"))

||| Tests representability as a finite native SDL float.
|||
validPropertyFloat : Double -> Bool
validPropertyFloat value = value >= -3.4028234663852886e38 && value <= 3.4028234663852886e38

||| Decodes a normalized property kind.
|||
private
fromTag : Bits32 -> PropertyType
fromTag 1 = Pointer
fromTag 2 = Text
fromTag 3 = Number
fromTag 4 = Floating
fromTag 5 = Boolean
fromTag _ = Missing

||| Returns the kind of a named property.
|||
export
propertyType : Properties -> String -> IO (Either SDLError PropertyType)
propertyType (MkProperties resource) name = withPropertyName "SDL_GetPropertyType" resource name $ \id =>
  Right . fromTag <$> primIO (prim__propertyType id name)

||| Tests for the presence of a property.
|||
export
hasProperty : Properties -> String -> IO (Either SDLError Bool)
hasProperty (MkProperties resource) name = withPropertyName "SDL_HasProperty" resource name $ \id =>
  Right . (/= 0) <$> primIO (prim__hasProperty id name)

||| Clears a named property.
|||
export
clearProperty : Properties -> String -> IO (Either SDLError ())
clearProperty (MkProperties resource) name = withPropertyName "SDL_ClearProperty" resource name $ \id =>
  check "SDL_ClearProperty" (prim__clearProperty id name)

||| Copies a string property while the group is locked. Nothing indicates no string value.
||| Native locking or allocation errors are returned as structured failures.
|||
export
getStringProperty : Properties -> String -> IO (Either SDLError (Maybe String))
getStringProperty (MkProperties resource) name = withPropertyName "SDL_GetStringProperty" resource name $ \id => do
  result <- primIO (prim__getStringProperty id name) >>= takeString
  case result of
    Just value => pure (Right (Just value))
    Nothing => do
      message <- getError
      if message == "" then pure (Right Nothing)
         else pure (Left (MkSDLError "SDL_GetStringProperty" message))

||| Sets a string property.
|||
export
setStringProperty : Properties -> String -> String -> IO (Either SDLError ())
setStringProperty (MkProperties resource) name value = withPropertyName "SDL_SetStringProperty" resource name $ \id =>
  if validCString value then check "SDL_SetStringProperty" (prim__setStringProperty id name value)
     else pure (Left (MkSDLError "SDL_SetStringProperty" "Property value contains a NUL byte"))

||| Sets a number property.
|||
export
setNumberProperty : Properties -> String -> Int64 -> IO (Either SDLError ())
setNumberProperty (MkProperties resource) name value = withPropertyName "SDL_SetNumberProperty" resource name $ \id =>
  check "SDL_SetNumberProperty" (prim__setNumberProperty id name value)

||| Reads a number property or the caller-provided fallback.
|||
export
getNumberProperty : Properties -> String -> Int64 -> IO (Either SDLError Int64)
getNumberProperty (MkProperties resource) name fallback = withPropertyName "SDL_GetNumberProperty" resource name $ \id =>
  Right <$> primIO (prim__getNumberProperty id name fallback)

||| Sets a float property.
|||
export
setFloatProperty : Properties -> String -> Double -> IO (Either SDLError ())
setFloatProperty (MkProperties resource) name value = withPropertyName "SDL_SetFloatProperty" resource name $ \id =>
  if validPropertyFloat value then check "SDL_SetFloatProperty" (prim__setFloatProperty id name value)
     else pure (Left (MkSDLError "SDL_SetFloatProperty" "Value exceeds finite float range"))

||| Reads a float property or the caller-provided fallback.
|||
export
getFloatProperty : Properties -> String -> Double -> IO (Either SDLError Double)
getFloatProperty (MkProperties resource) name fallback = withPropertyName "SDL_GetFloatProperty" resource name $ \id =>
  if validPropertyFloat fallback then Right <$> primIO (prim__getFloatProperty id name fallback)
     else pure (Left (MkSDLError "SDL_GetFloatProperty" "Fallback exceeds finite float range"))

||| Sets a boolean property.
|||
export
setBooleanProperty : Properties -> String -> Bool -> IO (Either SDLError ())
setBooleanProperty (MkProperties resource) name value = withPropertyName "SDL_SetBooleanProperty" resource name $ \id =>
  check "SDL_SetBooleanProperty" (prim__setBooleanProperty id name (if value then 1 else 0))

||| Reads a boolean property or the caller-provided fallback.
|||
export
getBooleanProperty : Properties -> String -> Bool -> IO (Either SDLError Bool)
getBooleanProperty (MkProperties resource) name fallback = withPropertyName "SDL_GetBooleanProperty" resource name $ \id =>
  Right . (/= 0) <$> primIO (prim__getBooleanProperty id name (if fallback then 1 else 0))

||| Unsafe synchronous bridge to an existing property group.
||| Never retain or destroy the native identifier.
|||
export
unsafeWithPropertiesId : String -> Properties -> (Bits32 -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithPropertiesId op (MkProperties resource) = useResource op resource
