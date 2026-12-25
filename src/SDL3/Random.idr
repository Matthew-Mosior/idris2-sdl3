module SDL3.Random

import SDL3.Error
import SDL3.Internal.Video
import SDL3.Raw

%default total

||| An explicit SDL pseudo-random state value.
||| Not suitable for cryptography or security-critical decisions.
|||
public export
record RandomState where
  constructor MkRandomState
  seed : Bits64

||| A generated value together with the successor state.
|||
public export
record RandomStep where
  constructor MkRandomStep
  nextState : RandomState
  randomValue : Bits32

||| Reads one unsigned native snapshot without a signed state conversion.
|||
readStep : AnyPtr -> IO RandomStep
readStep ptr = do
  state <- primIO (prim__randomSnapshot ptr 0)
  value <- primIO (prim__randomSnapshot ptr 1)
  pure (MkRandomStep (MkRandomState state) (cast value))

||| Generates 32 pseudo-random bits using only the supplied state.
|||
export
randomBits : RandomState -> IO (Either SDLError RandomStep)
randomBits state = withSnapshot "SDL_rand_bits_r" (prim__randomBits state.seed) readStep

||| Generates a value from zero through bound minus one.
||| The native bound must be a positive signed 32-bit integer.
|||
export
randomBelow : RandomState -> Nat -> IO (Either SDLError RandomStep)
randomBelow state bound =
  if bound == 0 || bound > 2147483647 then pure (Left (MkSDLError "SDL_rand_r" "Invalid bound"))
     else withSnapshot "SDL_rand_r" (prim__randomBelow state.seed (cast bound)) readStep
