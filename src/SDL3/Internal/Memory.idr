module SDL3.Internal.Memory

import SDL3.Raw

%default total

||| Copies a shim-owned UTF-8 string and releases the native allocation.
|||
export
takeString : Ptr String -> IO (Maybe String)
takeString ptr =
  if prim__nullPtr ptr /= 0
     then pure Nothing
     else do
       let value = prim__getString ptr
       primIO (prim__freeString ptr)
       pure (Just value)

||| A string that can cross a C NUL-terminated string boundary unchanged.
|||
export
validCString : String -> Bool
validCString value = not (elem '\0' (unpack value))

||| A nonempty name or path that can cross the C string boundary.
|||
export
validCName : String -> Bool
validCName value = value /= "" && validCString value
