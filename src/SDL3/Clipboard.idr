module SDL3.Clipboard

import SDL3.Error
import SDL3.Internal.Device
import SDL3.Internal.Resource
import SDL3.Internal.Video
import SDL3.Memory
import SDL3.Platform
import SDL3.Raw

%default total

||| Checks that a MIME selector can safely cross a C string boundary.
|||
public export
validClipboardMIME : String -> Bool
validClipboardMIME mime = mime /= "" && validPlatformText mime

||| Copies available MIME types within an explicit entry count bound.
|||
export
clipboardMIMETypesWithin : Nat -> IO (Either SDLError (List String))
clipboardMIMETypesWithin maximum =
  if maximum > 4096 then pure (Left (MkSDLError "clipboard MIME types" "Limit exceeds 4096"))
     else withVideoCheck "SDL_GetClipboardMimeTypes" $
       withResource (openNative "SDL_GetClipboardMimeTypes" (prim__clipboardTypes (cast maximum)))
         (\ptr => primIO (prim__clipboardTypesFree ptr))
         (\resource => useResource "clipboard MIME types" resource $ \ptr => do
           count <- primIO (prim__clipboardTypesCount ptr)
           collectChecked (cast count) 0 $ \i => checkedString "clipboard MIME type" (prim__clipboardTypesAt ptr i))

||| Copies available clipboard MIME types with the default count bound.
|||
export
clipboardMIMETypes : IO (Either SDLError (List String))
clipboardMIMETypes = clipboardMIMETypesWithin 256

||| Checks whether data of the given type is available.
|||
export
hasClipboardMIME : String -> IO (Either SDLError Bool)
hasClipboardMIME mime =
  if not (validClipboardMIME mime) then pure (Left (MkSDLError "SDL_HasClipboardData" "Invalid MIME selector"))
     else withVideoCheck "SDL_HasClipboardData" (boolQuery (prim__clipboardHasMime mime))

||| Clears the system clipboard. Only call on an intended application action.
|||
export
clearClipboardData : IO (Either SDLError ())
clearClipboardData = withVideoCheck "SDL_ClearClipboardData" (check "SDL_ClearClipboardData" prim__clipboardClear)

||| Reads binary clipboard data into an exact-sized scoped buffer.
||| SDL allocates its result before the limit can be checked.
||| No additional NUL terminator is included in the returned logical bytes.
|||
export
withClipboardData : String -> Nat -> ((n : Nat) -> ByteBuffer n -> IO (Either SDLError a)) -> IO (Either SDLError a)
withClipboardData mime maximum action =
  if not (validClipboardMIME mime) || maximum > 18446744073709551615
     then pure (Left (MkSDLError "SDL_GetClipboardData" "Invalid MIME selector or size limit"))
     else withVideoCheck "SDL_GetClipboardData" $
       withResource (openNative "SDL_GetClipboardData" (prim__clipboardData mime (cast maximum)))
         (\ptr => primIO (prim__clipboardDataFree ptr))
         (\resource => useResource "clipboard data" resource $ \ptr => do
           size <- primIO (prim__clipboardDataSize ptr)
           let n : Nat = cast size
           withBytes n $ \buffer => unsafeWithBufferPtr "clipboard copy" buffer $ \dest => do
             copied <- check "clipboard copy" (prim__clipboardDataCopy ptr dest size 0)
             case copied of
               Left err => pure (Left err)
               Right () => action n buffer)
