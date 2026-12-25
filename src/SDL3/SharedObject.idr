module SDL3.SharedObject

import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Platform
import SDL3.Raw

%default total

||| An owned dynamic library, not an automatically callable Idris module.
|||
export
data SharedObject : Type where
  MkSharedObject : Resource AnyPtr -> SharedObject

||| A resolved native function pointer held in a native slot.
||| Aliases are invalidated at the end of its enclosing library scope.
|||
export
data SharedFunction : Type where
  MkSharedFunction : Resource AnyPtr -> SharedFunction

||| Loads trusted native code for the duration of the callback.
||| Loading native code can execute its initialization routines.
|||
export
withSharedObject : String -> (SharedObject -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSharedObject path action =
  if path == "" || not (validPlatformText path)
     then pure (Left (MkSDLError "SDL_LoadObject" "Invalid object path"))
     else withResource (openNative "SDL_LoadObject" (prim__sharedLoad path))
            (\p => primIO (prim__sharedUnload p)) (action . MkSharedObject)

||| Resolves an exported C function without guessing its signature.
||| The native slot is released before the shared object can be unloaded.
|||
export
withSharedFunction : SharedObject -> String -> (SharedFunction -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSharedFunction (MkSharedObject resource) name action =
  if name == "" || not (validPlatformText name)
     then pure (Left (MkSDLError "SDL_LoadFunction" "Invalid symbol name"))
     else useResource "SDL_LoadFunction" resource $ \ptr =>
       withResource (openNative "SDL_LoadFunction" (prim__sharedSymbol ptr name))
         (\p => primIO (prim__free p)) (action . MkSharedFunction)

||| Unsafe native interop. The pointer refers to a slot whose first member
||| is SDL_FunctionPointer. A C adapter must supply the exact ABI before calling.
||| Never retain the slot or resolved function after the callback.
|||
export
unsafeWithSharedFunctionSlot : SharedFunction -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithSharedFunctionSlot (MkSharedFunction slot) = useResource "shared function slot" slot
