module SDL3.Render.Types

import public SDL3.Video.Types

%default total

||| Subpixel coordinates in the space specified by the rendering operation.
|||
public export
record FPoint where
  constructor MkFPoint
  x : Double
  y : Double

||| A subpixel rectangle.
|||
public export
record FRect where
  constructor MkFRect
  x : Double
  y : Double
  width : Double
  height : Double

||| Eight-bit red, green, blue and alpha channels.
|||
public export
record Color where
  constructor MkColor
  red : Bits8
  green : Bits8
  blue : Bits8
  alpha : Bits8

public export
Eq Color where
  MkColor r g b a == MkColor r' g' b' a' =
    r == r' && g == g' && b == b' && a == a'

||| Let SDL select a renderer, or require a named rendering driver.
|||
public export
data RendererDriver = Automatic | Named String

||| Standard native blend modes, resolved using the SDL headers.
|||
public export
data BlendMode = BlendNone | AlphaBlend | AdditiveBlend | ModulateBlend
               | MultiplyBlend | PremultipliedBlend | PremultipliedAdd

||| A native blend mode snapshot, including unfamiliar modes.
|||
public export
record BlendModeCode where
  constructor MkBlendModeCode
  value : Bits32

public export
Eq BlendModeCode where
  MkBlendModeCode x == MkBlendModeCode y = x == y

||| Packed byte-order formats supported by the checked upload API.
|||
public export
data PackedPixelFormat = RGBA32 | BGRA32 | ARGB32 | ABGR32 | RGB24 | BGR24

||| Number of bytes per pixel of a supported packed format.
|||
public export
bytesPerPixel : PackedPixelFormat -> Nat
bytesPerPixel RGB24 = 3
bytesPerPixel BGR24 = 3
bytesPerPixel _ = 4

||| Texture usage. Streaming allows locked uploads and Target allows drawing to it.
|||
public export
data TextureAccess = Static | Streaming | Target

||| Texture allocation parameters, with a packed byte-order format.
|||
public export
record TextureConfig where
  constructor MkTextureConfig
  format : PackedPixelFormat
  access : TextureAccess
  size : Size

||| Supported sampling modes.
|||
public export
data TextureScaleMode = Nearest | Linear | UnknownScaleMode

||| Orientation of a rendered texture.
|||
public export
data TextureFlip = NoFlip | FlipHorizontal | FlipVertical | FlipBoth

||| A texture rotation in clockwise degrees, with optional destination-relative center.
|||
public export
record TextureTransform where
  constructor MkTextureTransform
  angle : Double
  center : Maybe FPoint
  flip : TextureFlip

||| Logical presentation policy.
|||
public export
data PresentationMode = Stretch | Letterbox | Overscan | IntegerScale

||| Logical rendering resolution and how it maps to the output.
|||
public export
data LogicalPresentation = Disabled | Presented Size PresentationMode | UnknownPresentation Size

||| One vertex with a color and normalized texture coordinates.
|||
public export
record Vertex where
  constructor MkVertex
  position : FPoint
  color : Color
  uv : FPoint

||| An unindexed triangle. The type guarantees three vertices per primitive.
|||
public export
record Triangle where
  constructor MkTriangle
  first : Vertex
  second : Vertex
  third : Vertex
