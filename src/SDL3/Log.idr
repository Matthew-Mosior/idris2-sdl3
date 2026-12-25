module SDL3.Log

import SDL3.Raw

%default total

||| A supported logging priority.
|||
public export
data LogPriority = Trace | Verbose | Debug | Info | Warn | Error | Critical

||| Maps a typed log priority to a shim tag.
|||
private
priorityTag : LogPriority -> Bits32
priorityTag Trace = 0
priorityTag Verbose = 1
priorityTag Debug = 2
priorityTag Info = 3
priorityTag Warn = 4
priorityTag Error = 5
priorityTag Critical = 6

||| Logs a literal message. Category zero is the application category.
|||
export
logMessage : Bits32 -> LogPriority -> String -> IO ()
logMessage category priority message = do
  native <- primIO (prim__logPriority (priorityTag priority))
  primIO (prim__logMessage category native message)

||| Sets the logging threshold for a category.
|||
export
setLogPriority : Bits32 -> LogPriority -> IO ()
setLogPriority category priority = do
  native <- primIO (prim__logPriority (priorityTag priority))
  primIO (prim__setLogPriority category native)

||| Returns the native priority number for a category.
|||
export
getLogPriority : Bits32 -> IO Bits32
getLogPriority category = primIO (prim__getLogPriority category)

||| Restores SDL logging defaults.
|||
export
resetLogPriorities : IO ()
resetLogPriorities = primIO prim__resetLogPriorities
