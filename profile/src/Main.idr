module Main

import SDL3
import System

%default total

||| Reads the SDL timer n times and keeps a checksum.
|||
loop : Nat -> Bits64 -> IO Bits64
loop Z acc = pure acc
loop (S n) acc = do
  x <- ticksNS
  loop n (acc + x)

||| Reports elapsed time for a simple real-world FFI workload.
|||
covering
main : IO ()
main = do
  case !prepareMain of
    Left err => die (show err)
    Right () => do
      start <- ticksNS
      checksum <- loop 100000 0
      stop <- ticksNS
      putStrLn ("100000 timer calls, ns: " ++ show (stop - start))
      putStrLn ("checksum: " ++ show checksum)
