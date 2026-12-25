module Main

import SDL3
import System

%default covering

||| Uses only portable device-independent services.
|||
demo : IO (Either SDLError ())
demo = do
  Right stamp <- getCurrentTime | Left err => pure (Left err)
  Right date <- timeToCalendar CalendarUTC stamp | Left err => pure (Left err)
  putStrLn ("UTC date: " ++ show date.year ++ "-" ++ show date.month ++ "-" ++ show date.day)
  Right value <- randomBelow (MkRandomState 12345) 100 | Left err => pure (Left err)
  putStrLn ("Repeatable random value: " ++ show value.randomValue)
  withEnvironment EmptyEnvironment $ \env => do
    Right () <- setEnvironmentVariable env "SDL3_EXAMPLE" "private value" True | Left err => pure (Left err)
    Right vars <- environmentVariables env | Left err => pure (Left err)
    traverse_ putStrLn vars
    pure (Right ())

||| Prepares the main thread and reports both operation and shutdown failures.
|||
main : IO ()
main = do
  Right () <- prepareMain | Left err => die (show err)
  result <- demo
  cleanup <- shutdown
  case (result, cleanup) of
    (Left err, _) => die (show err)
    (Right (), Left err) => die (show err)
    (Right (), Right ()) => pure ()
