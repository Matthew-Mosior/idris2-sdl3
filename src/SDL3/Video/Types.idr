module SDL3.Video.Types

%default total

||| An SDL display instance identifier. A display can disappear after a query.
|||
public export
record DisplayID where
  constructor MkDisplayID
  value : Bits32

public export
Eq DisplayID where
  MkDisplayID x == MkDisplayID y = x == y

public export
Show DisplayID where
  show (MkDisplayID x) = show x

||| An SDL window instance identifier, not an owned window handle.
|||
public export
record WindowID where
  constructor MkWindowID
  value : Bits32

public export
Eq WindowID where
  MkWindowID x == MkWindowID y = x == y

public export
Show WindowID where
  show (MkWindowID x) = show x

||| A size in window coordinates or pixels, as specified by the operation.
|||
public export
record Size where
  constructor MkSize
  width : Int32
  height : Int32

public export
Eq Size where
  MkSize w h == MkSize w' h' = w == w' && h == h'

public export
Show Size where
  show (MkSize w h) = show w ++ "x" ++ show h

||| A signed point in desktop coordinates.
|||
public export
record Point where
  constructor MkPoint
  x : Int32
  y : Int32

public export
Eq Point where
  MkPoint x y == MkPoint x' y' = x == x' && y == y'

||| A rectangle in the coordinate space specified by the operation.
|||
public export
record Rect where
  constructor MkRect
  x : Int32
  y : Int32
  width : Int32
  height : Int32

public export
Eq Rect where
  MkRect x y w h == MkRect x' y' w' h' =
    x == x' && y == y' && w == w' && h == h'

||| The four sizes of a window's decorations.
|||
public export
record WindowBorders where
  constructor MkWindowBorders
  top : Int32
  left : Int32
  bottom : Int32
  right : Int32

||| True for positive dimensions suitable for creating or resizing a window.
|||
public export
positiveSize : Size -> Bool
positiveSize (MkSize w h) = w > 0 && h > 0

||| True for nonnegative limits, where zero removes a window size limit.
|||
public export
nonnegativeSize : Size -> Bool
nonnegativeSize (MkSize w h) = w >= 0 && h >= 0

||| A copied display mode with no retained SDL pointers.
||| The refresh rate may be zero if unknown.
|||
public export
record DisplayMode where
  constructor MkDisplayMode
  display : DisplayID
  format : Bits32
  size : Size
  pixelDensity : Double
  refreshRate : Double
  refreshNumerator : Int32
  refreshDenominator : Int32
