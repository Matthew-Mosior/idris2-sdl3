module SDL3.Hints

import SDL3.Raw
import SDL3.Error
import SDL3.Internal.Memory

%default total

||| The priority of a hint value.
|||
public export
data HintPriority = Default | Normal | Override

||| Maps a hint priority to a shim tag.
|||
private
priorityTag : HintPriority -> Bits32
priorityTag Default = 0
priorityTag Normal = 1
priorityTag Override = 2

||| Sets a hint at normal priority. A higher-priority value may reject it.
|||
export
setHint : String -> String -> IO (Either SDLError ())
setHint name value =
  if validCName name && validCString value
     then check "SDL_SetHint" (prim__setHint name value)
     else pure (Left (MkSDLError "SDL_SetHint" "Invalid hint name or value"))

||| Sets a hint using the requested priority.
|||
export
setHintWithPriority : String -> String -> HintPriority -> IO (Either SDLError ())
setHintWithPriority name value priority =
  if validCName name && validCString value
     then check "SDL_SetHintWithPriority" (prim__setHintPriority name value (priorityTag priority))
     else pure (Left (MkSDLError "SDL_SetHintWithPriority" "Invalid hint name or value"))

||| Returns an owned copy of a hint if present.
|||
export
getHint : String -> IO (Maybe String)
getHint name =
  if validCName name then primIO (prim__getHint name) >>= takeString
     else pure Nothing

||| Resets a single hint.
|||
export
resetHint : String -> IO (Either SDLError ())
resetHint name =
  if validCName name then check "SDL_ResetHint" (prim__resetHint name)
     else pure (Left (MkSDLError "SDL_ResetHint" "Invalid hint name"))

||| Resets all hints.
|||
export
resetHints : IO ()
resetHints = primIO prim__resetHints
