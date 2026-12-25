module SDL3.Error

import SDL3.Raw
import SDL3.Internal.Memory

%default total

||| A failed SDL operation and its diagnostic message.
|||
public export
record SDLError where
  constructor MkSDLError
  operation : String
  message : String

public export
Show SDLError where
  show e = e.operation ++ ": " ++ e.message

||| Copies the last error from the calling SDL thread.
|||
export
getError : IO String
getError = do
  ptr <- primIO prim__getError
  value <- takeString ptr
  pure (maybe "Unable to copy SDL error" id value)

||| Captures an error immediately after a failed native call.
|||
export
failure : String -> IO SDLError
failure op = do
  msg <- getError
  pure (MkSDLError op (if msg == "" then "SDL reported failure without a diagnostic" else msg))

||| Converts an SDL boolean success result into an explicit error.
||| Clears stale diagnostics before the operation and uses its result to detect failure.
|||
export
check : String -> PrimIO Bits32 -> IO (Either SDLError ())
check op action = do
  _ <- primIO prim__clearError
  result <- primIO action
  if result /= 0 then pure (Right ()) else Left <$> failure op

||| Clears the error on the current SDL thread.
|||
export
clearError : IO ()
clearError = do
  _ <- primIO prim__clearError
  pure ()

||| Sets an SDL error using literal text.
|||
export
setError : String -> IO ()
setError msg = do
  _ <- primIO (prim__setError msg)
  pure ()
