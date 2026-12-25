module SDL3.Timer

import SDL3.Raw
import Data.Linear.Ref1

%default total

||| Reads elapsed milliseconds.
|||
export
ticks : IO Bits64
ticks = primIO prim__ticks

||| Reads elapsed nanoseconds through the real-world linear FFI.
|||
export
ticksNS : IO Bits64
ticksNS = runIO ticksNS1

||| Reads a high-resolution counter.
|||
export
performanceCounter : IO Bits64
performanceCounter = primIO prim__performanceCounter

||| Returns counter ticks per second.
|||
export
performanceFrequency : IO Bits64
performanceFrequency = primIO prim__performanceFrequency

||| Waits for at least the requested milliseconds.
|||
export
delay : Bits32 -> IO ()
delay ms = primIO (prim__delay ms)

||| Waits for at least the requested nanoseconds.
|||
export
delayNS : Bits64 -> IO ()
delayNS ns = primIO (prim__delayNS ns)
