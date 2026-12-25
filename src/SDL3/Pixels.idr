module SDL3.Pixels

import SDL3.Error
import SDL3.Raw
import SDL3.App
import SDL3.Memory
import SDL3.Internal.Video
import public SDL3.Render.Types

%default total

||| A native pixel format code, including formats unknown to the Idris API.
|||
public export
record PixelFormat where
  constructor MkPixelFormat
  value : Bits32

public export
Eq PixelFormat where
  MkPixelFormat x == MkPixelFormat y = x == y

||| A native colorspace code. Setting metadata does not convert the pixels.
|||
public export
record Colorspace where
  constructor MkColorspace
  value : Bits32

||| Common named colorspaces resolved through the native headers.
|||
public export
data NamedColorspace = SRGB | SRGBLinear | HDR10 | JPEGColorspace
                     | BT601Limited | BT601Full | BT709Limited | BT709Full
                     | BT2020Limited | BT2020Full

||| Resolves a named colorspace into its native code.
|||
export
colorspaceCode : NamedColorspace -> IO Colorspace
colorspaceCode SRGB = MkColorspace <$> primIO (prim__namedColorspace 0)
colorspaceCode SRGBLinear = MkColorspace <$> primIO (prim__namedColorspace 1)
colorspaceCode HDR10 = MkColorspace <$> primIO (prim__namedColorspace 2)
colorspaceCode JPEGColorspace = MkColorspace <$> primIO (prim__namedColorspace 3)
colorspaceCode BT601Limited = MkColorspace <$> primIO (prim__namedColorspace 4)
colorspaceCode BT601Full = MkColorspace <$> primIO (prim__namedColorspace 5)
colorspaceCode BT709Limited = MkColorspace <$> primIO (prim__namedColorspace 6)
colorspaceCode BT709Full = MkColorspace <$> primIO (prim__namedColorspace 7)
colorspaceCode BT2020Limited = MkColorspace <$> primIO (prim__namedColorspace 8)
colorspaceCode BT2020Full = MkColorspace <$> primIO (prim__namedColorspace 9)

||| Named native formats. Availability of individual operations is format-dependent.
|||
public export
data SurfaceFormat
  = Packed PackedPixelFormat
  | Index1LSB | Index1MSB | Index2LSB | Index2MSB | Index4LSB | Index4MSB | Index8
  | RGB332 | RGB565 | BGR565 | XRGB1555 | ARGB1555 | RGBA5551 | ARGB4444 | RGBA4444
  | XRGB8888 | XBGR8888 | RGBX8888 | BGRX8888 | ARGB8888 | RGBA8888 | ABGR8888 | BGRA8888
  | ARGB2101010 | RGBA64 | RGBA64Float | RGBA128Float
  | YV12 | IYUV | YUY2 | UYVY | YVYU | NV12 | NV21 | P010
  | NativeFormat PixelFormat

||| Copied native format metadata. No cache or palette pointers are retained.
|||
public export
record PixelFormatInfo where
  constructor MkPixelFormatInfo
  bitsPerPixel : Bits8
  storageBytes : Bits8
  redMask : Bits32
  greenMask : Bits32
  blueMask : Bits32
  alphaMask : Bits32
  indexed : Bool
  fourCC : Bool
  hasAlpha : Bool

||| Unsafe decoder for an allocated native four-channel snapshot.
|||
export
unsafeReadRGBA : AnyPtr -> IO Color
unsafeReadRGBA ptr = do
  r <- primIO (prim__snapshotInt ptr 0)
  g <- primIO (prim__snapshotInt ptr 1)
  b <- primIO (prim__snapshotInt ptr 2)
  a <- primIO (prim__snapshotInt ptr 3)
  pure (MkColor (cast r) (cast g) (cast b) (cast a))

||| Executes a native pixel query under the existing main-thread policy.
|||
private
pixelQuery : String -> IO (Either SDLError a) -> IO (Either SDLError a)
pixelQuery op action = do
  result <- requireMainThread op
  case result of
    Left err => pure (Left err)
    Right () => action

||| Resolves named format constants through the native headers.
|||
export
surfaceFormatCode : SurfaceFormat -> IO PixelFormat
surfaceFormatCode (NativeFormat code) = pure code
surfaceFormatCode (Packed format) =
  let tag : Bits32 = case format of
                       RGBA32 => 0
                       BGRA32 => 1
                       ARGB32 => 2
                       ABGR32 => 3
                       RGB24 => 4
                       BGR24 => 5
   in MkPixelFormat <$> primIO (prim__packedPixelFormat tag)
surfaceFormatCode Index1LSB = MkPixelFormat <$> primIO (prim__surfaceFormat 0)
surfaceFormatCode Index1MSB = MkPixelFormat <$> primIO (prim__surfaceFormat 1)
surfaceFormatCode Index2LSB = MkPixelFormat <$> primIO (prim__surfaceFormat 2)
surfaceFormatCode Index2MSB = MkPixelFormat <$> primIO (prim__surfaceFormat 3)
surfaceFormatCode Index4LSB = MkPixelFormat <$> primIO (prim__surfaceFormat 4)
surfaceFormatCode Index4MSB = MkPixelFormat <$> primIO (prim__surfaceFormat 5)
surfaceFormatCode Index8 = MkPixelFormat <$> primIO (prim__surfaceFormat 6)
surfaceFormatCode RGB332 = MkPixelFormat <$> primIO (prim__surfaceFormat 7)
surfaceFormatCode RGB565 = MkPixelFormat <$> primIO (prim__surfaceFormat 8)
surfaceFormatCode BGR565 = MkPixelFormat <$> primIO (prim__surfaceFormat 9)
surfaceFormatCode XRGB1555 = MkPixelFormat <$> primIO (prim__surfaceFormat 10)
surfaceFormatCode ARGB1555 = MkPixelFormat <$> primIO (prim__surfaceFormat 11)
surfaceFormatCode RGBA5551 = MkPixelFormat <$> primIO (prim__surfaceFormat 12)
surfaceFormatCode ARGB4444 = MkPixelFormat <$> primIO (prim__surfaceFormat 13)
surfaceFormatCode RGBA4444 = MkPixelFormat <$> primIO (prim__surfaceFormat 14)
surfaceFormatCode XRGB8888 = MkPixelFormat <$> primIO (prim__surfaceFormat 15)
surfaceFormatCode XBGR8888 = MkPixelFormat <$> primIO (prim__surfaceFormat 16)
surfaceFormatCode RGBX8888 = MkPixelFormat <$> primIO (prim__surfaceFormat 17)
surfaceFormatCode BGRX8888 = MkPixelFormat <$> primIO (prim__surfaceFormat 18)
surfaceFormatCode ARGB8888 = MkPixelFormat <$> primIO (prim__surfaceFormat 19)
surfaceFormatCode RGBA8888 = MkPixelFormat <$> primIO (prim__surfaceFormat 20)
surfaceFormatCode ABGR8888 = MkPixelFormat <$> primIO (prim__surfaceFormat 21)
surfaceFormatCode BGRA8888 = MkPixelFormat <$> primIO (prim__surfaceFormat 22)
surfaceFormatCode ARGB2101010 = MkPixelFormat <$> primIO (prim__surfaceFormat 23)
surfaceFormatCode RGBA64 = MkPixelFormat <$> primIO (prim__surfaceFormat 24)
surfaceFormatCode RGBA64Float = MkPixelFormat <$> primIO (prim__surfaceFormat 25)
surfaceFormatCode RGBA128Float = MkPixelFormat <$> primIO (prim__surfaceFormat 26)
surfaceFormatCode YV12 = MkPixelFormat <$> primIO (prim__surfaceFormat 27)
surfaceFormatCode IYUV = MkPixelFormat <$> primIO (prim__surfaceFormat 28)
surfaceFormatCode YUY2 = MkPixelFormat <$> primIO (prim__surfaceFormat 29)
surfaceFormatCode UYVY = MkPixelFormat <$> primIO (prim__surfaceFormat 30)
surfaceFormatCode YVYU = MkPixelFormat <$> primIO (prim__surfaceFormat 31)
surfaceFormatCode NV12 = MkPixelFormat <$> primIO (prim__surfaceFormat 32)
surfaceFormatCode NV21 = MkPixelFormat <$> primIO (prim__surfaceFormat 33)
surfaceFormatCode P010 = MkPixelFormat <$> primIO (prim__surfaceFormat 34)

||| Copies the native name of a format.
|||
export
getPixelFormatName : PixelFormat -> IO (Either SDLError String)
getPixelFormatName (MkPixelFormat code) = pixelQuery "SDL_GetPixelFormatName" $
  checkedString "SDL_GetPixelFormatName" (prim__pixelFormatName code)

||| Decodes the native format metadata snapshot.
|||
private
readFormatInfo : AnyPtr -> IO PixelFormatInfo
readFormatInfo ptr = do
  bits <- primIO (prim__snapshotInt ptr 0)
  bytes <- primIO (prim__snapshotInt ptr 1)
  r <- primIO (prim__snapshotInt ptr 2)
  g <- primIO (prim__snapshotInt ptr 3)
  b <- primIO (prim__snapshotInt ptr 4)
  a <- primIO (prim__snapshotInt ptr 5)
  indexed <- primIO (prim__snapshotInt ptr 6)
  fourCC <- primIO (prim__snapshotInt ptr 7)
  alpha <- primIO (prim__snapshotInt ptr 8)
  pure (MkPixelFormatInfo (cast bits) (cast bytes) (cast r) (cast g) (cast b) (cast a)
                         (indexed /= 0) (fourCC /= 0) (alpha /= 0))

||| Queries copied metadata for a format supported by SDL's details API.
|||
export
getPixelFormatInfo : PixelFormat -> IO (Either SDLError PixelFormatInfo)
getPixelFormatInfo (MkPixelFormat code) = pixelQuery "SDL_GetPixelFormatDetails" $
  withSnapshot "SDL_GetPixelFormatDetails" (prim__pixelFormatInfo code) readFormatInfo

||| Maps a color to a non-indexed packed pixel value of at most 32 bits.
|||
export
mapPixelRGBA : PixelFormat -> Color -> IO (Either SDLError Bits32)
mapPixelRGBA (MkPixelFormat code) (MkColor r g b a) = pixelQuery "SDL_MapRGBA" $
  withSnapshot "SDL_MapRGBA" (prim__mapPixelRGBA code r g b a) (\p => cast <$> primIO (prim__snapshotInt p 0))

||| Decodes a non-indexed packed pixel value of at most 32 bits.
|||
export
unmapPixelRGBA : PixelFormat -> Bits32 -> IO (Either SDLError Color)
unmapPixelRGBA (MkPixelFormat code) pixel = pixelQuery "SDL_GetRGBA" $
  withSnapshot "SDL_GetRGBA" (prim__unmapPixelRGBA code pixel) unsafeReadRGBA

||| Converts distinct packed pixel buffers with explicit input and output pitches.
||| Indexed formats, FourCC formats and unaligned word pitches are rejected.
|||
export
convertPixelBuffer : {n, m : Nat} -> Size -> PixelFormat -> ByteBuffer n -> Int32 ->
                     PixelFormat -> ByteBuffer m -> Int32 -> IO (Either SDLError ())
convertPixelBuffer (MkSize w h) (MkPixelFormat srcFormat) src srcPitch (MkPixelFormat dstFormat) dst dstPitch =
  unsafeWithBufferPtr "SDL_ConvertPixels" src $ \s =>
    unsafeWithBufferPtr "SDL_ConvertPixels" dst $ \d =>
      let srcLength : Bits64 = cast n
          dstLength : Bits64 = cast m
       in if the Nat (cast srcLength) /= n || the Nat (cast dstLength) /= m
             then pure (Left (MkSDLError "SDL_ConvertPixels" "Buffer length exceeds 64 bits"))
             else check "SDL_ConvertPixels" (prim__convertPixelBuffer (cast w) (cast h)
                       srcFormat s srcLength (cast srcPitch) dstFormat d dstLength (cast dstPitch))
