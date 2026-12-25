module SDL3.Surface

import SDL3.Error
import SDL3.Raw
import SDL3.Memory
import SDL3.Internal.Memory
import SDL3.Internal.Resource
import SDL3.Internal.Video
import public SDL3.Pixels

%default total

||| An owned main-thread-confined CPU surface.
|||
export
data Surface : Type where
  MkSurface : Resource AnyPtr -> Surface

||| An owned palette reference. Surfaces retain their own native references.
|||
export
data Palette : Type where
  MkPalette : Resource AnyPtr -> Palette

||| Copied metadata from a live surface. Pitch is in bytes.
|||
public export
record SurfaceInfo where
  constructor MkSurfaceInfo
  size : Size
  pitch : Int32
  format : PixelFormat

||| Unsafe interop bridge for synchronous operations. Never retain or destroy the pointer.
|||
export
unsafeWithSurfacePtr : String -> Surface -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithSurfacePtr op (MkSurface resource) = useResource op resource

||| Acquires a native pointer and captures the native error if it is null.
|||
private
acquire : String -> PrimIO AnyPtr -> IO (Either SDLError AnyPtr)
acquire op action = do
  ptr <- primIO action
  missing <- primIO (prim__isNull ptr)
  if missing /= 0 then Left <$> failure op else pure (Right ptr)

||| Unsafe bridge for a native call returning a new owned surface.
||| Never pass a borrowed surface or transfer its ownership from the callback.
|||
export
unsafeWithOwnedSurface : String -> PrimIO AnyPtr -> (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
unsafeWithOwnedSurface op action body =
  withResource (acquire op action) (\p => primIO (prim__destroySurface p)) (body . MkSurface)

||| Creates a zero-initialized CPU surface within a resource scope.
|||
export
withSurface : Size -> SurfaceFormat -> (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSurface size@(MkSize w h) format action =
  if positiveSize size
     then do
       MkPixelFormat code <- surfaceFormatCode format
       unsafeWithOwnedSurface "SDL_CreateSurface" (prim__createSurface (cast w) (cast h) code) action
     else pure (Left (MkSDLError "SDL_CreateSurface" "Invalid surface size"))

||| Creates an independent duplicate of a live surface.
|||
export
withDuplicateSurface : Surface -> (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
withDuplicateSurface surface action = unsafeWithSurfacePtr "SDL_DuplicateSurface" surface $ \ptr =>
  unsafeWithOwnedSurface "SDL_DuplicateSurface" (prim__duplicateSurface ptr) action

||| Converts a surface to a new owned surface in another format.
|||
export
withConvertedSurface : Surface -> SurfaceFormat -> (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
withConvertedSurface surface format action = unsafeWithSurfacePtr "SDL_ConvertSurface" surface $ \ptr => do
  MkPixelFormat code <- surfaceFormatCode format
  unsafeWithOwnedSurface "SDL_ConvertSurface" (prim__convertSurface ptr code) action

||| Converts the public filtering choice to its native shim tag.
|||
private
scaleTag : TextureScaleMode -> Either SDLError Bits32
scaleTag Nearest = Right 0
scaleTag Linear = Right 1
scaleTag UnknownScaleMode = Left (MkSDLError "surface scaling" "Unknown scale mode")

||| Creates a scaled copy of a surface.
|||
export
withScaledSurface : Surface -> Size -> TextureScaleMode -> (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
withScaledSurface surface size@(MkSize w h) mode action =
  unsafeWithSurfacePtr "SDL_ScaleSurface" surface $ \ptr =>
    case scaleTag mode of
      Left err => pure (Left err)
      Right tag => if positiveSize size
         then unsafeWithOwnedSurface "SDL_ScaleSurface" (prim__scaleSurface ptr (cast w) (cast h) tag) action
         else pure (Left (MkSDLError "SDL_ScaleSurface" "Invalid surface size"))

||| Loads a BMP image into a managed surface.
|||
export
withBMPSurface : String -> (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
withBMPSurface path action =
  if validCName path then unsafeWithOwnedSurface "SDL_LoadBMP" (prim__loadSurfaceBMP path) action
     else pure (Left (MkSDLError "SDL_LoadBMP" "Invalid BMP path"))

||| Saves a live surface in BMP format.
|||
export
saveSurfaceBMP : Surface -> String -> IO (Either SDLError ())
saveSurfaceBMP surface path = unsafeWithSurfacePtr "SDL_SaveBMP" surface $ \ptr =>
  if validCName path then check "SDL_SaveBMP" (prim__saveSurfaceBMP ptr path)
     else pure (Left (MkSDLError "SDL_SaveBMP" "Invalid BMP path"))

||| Decodes the native surface metadata snapshot.
|||
private
readSurfaceInfo : AnyPtr -> IO SurfaceInfo
readSurfaceInfo ptr = do
  size <- readSize ptr
  pitch <- primIO (prim__snapshotInt ptr 2)
  format <- primIO (prim__snapshotInt ptr 3)
  pure (MkSurfaceInfo size (cast pitch) (MkPixelFormat (cast format)))

||| Queries current surface dimensions, pitch and pixel format.
|||
export
getSurfaceInfo : Surface -> IO (Either SDLError SurfaceInfo)
getSurfaceInfo surface = unsafeWithSurfacePtr "surface info" surface $ \ptr =>
  withSnapshot "surface info" (prim__surfaceInfo ptr) readSurfaceInfo

||| Reads one pixel with bounds checking and conversion to RGBA.
|||
export
readSurfacePixel : Surface -> Point -> IO (Either SDLError Color)
readSurfacePixel surface (MkPoint x y) = unsafeWithSurfacePtr "SDL_ReadSurfacePixel" surface $ \ptr =>
  withSnapshot "SDL_ReadSurfacePixel" (prim__readSurfacePixel ptr (cast x) (cast y)) unsafeReadRGBA

||| Writes one pixel with bounds checking and native format conversion.
|||
export
writeSurfacePixel : Surface -> Point -> Color -> IO (Either SDLError ())
writeSurfacePixel surface (MkPoint x y) (MkColor r g b a) = unsafeWithSurfacePtr "SDL_WriteSurfacePixel" surface $ \ptr =>
  check "SDL_WriteSurfacePixel" (prim__writeSurfacePixel ptr (cast x) (cast y) r g b a)

||| Maps a color using the surface format and its attached palette.
|||
export
mapSurfaceRGBA : Surface -> Color -> IO (Either SDLError Bits32)
mapSurfaceRGBA surface (MkColor r g b a) = unsafeWithSurfacePtr "SDL_MapSurfaceRGBA" surface $ \ptr =>
  withSnapshot "SDL_MapSurfaceRGBA" (prim__mapSurfaceRGBA ptr r g b a) (\p => cast <$> primIO (prim__snapshotInt p 0))

||| Encodes an optional rectangle for a native SDL call.
|||
private
withRect : Maybe Rect -> (Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> a) -> a
withRect Nothing f = f 1 0 0 0 0
withRect (Just (MkRect x y w h)) f = f 0 (cast x) (cast y) (cast w) (cast h)

||| Fills a rectangle, or the entire surface, with a native mapped pixel value.
|||
export
fillSurfacePixel : Surface -> Maybe Rect -> Bits32 -> IO (Either SDLError ())
fillSurfacePixel surface rect pixel = unsafeWithSurfacePtr "SDL_FillSurfaceRect" surface $ \ptr =>
  withRect rect $ \whole, x, y, w, h =>
    check "SDL_FillSurfaceRect" (prim__fillSurfaceRect ptr whole x y w h pixel)

||| Maps a color and fills a rectangle, respecting the surface clip rectangle.
|||
export
fillSurface : Surface -> Maybe Rect -> Color -> IO (Either SDLError ())
fillSurface surface rect color = do
  result <- mapSurfaceRGBA surface color
  case result of
    Left err => pure (Left err)
    Right pixel => fillSurfacePixel surface rect pixel

||| Returns the current clipping rectangle.
|||
export
getSurfaceClipRect : Surface -> IO (Either SDLError Rect)
getSurfaceClipRect surface = unsafeWithSurfacePtr "SDL_GetSurfaceClipRect" surface $ \ptr =>
  withSnapshot "SDL_GetSurfaceClipRect" (prim__surfaceClipRect ptr) readRect

||| Sets the clipping rectangle. False means no intersection, not an SDL error.
|||
export
setSurfaceClipRect : Surface -> Maybe Rect -> IO (Either SDLError Bool)
setSurfaceClipRect surface rect = unsafeWithSurfacePtr "SDL_SetSurfaceClipRect" surface $ \ptr =>
  withRect rect $ \whole, x, y, w, h =>
    Right . (/= 0) <$> primIO (prim__setSurfaceClipRect ptr whole x y w h)

||| Copies a source rectangle to a destination point. SDL applies clipping.
|||
export
blitSurface : Surface -> Maybe Rect -> Surface -> Point -> IO (Either SDLError ())
blitSurface src rect dst (MkPoint dx dy) =
  unsafeWithSurfacePtr "SDL_BlitSurface" src $ \s =>
    unsafeWithSurfacePtr "SDL_BlitSurface" dst $ \d =>
      withRect rect $ \whole, x, y, w, h =>
        check "SDL_BlitSurface" (prim__blitSurface s d whole x y w h (cast dx) (cast dy))

||| Scales and copies a source rectangle into a destination rectangle.
|||
export
blitSurfaceScaled : Surface -> Maybe Rect -> Surface -> Maybe Rect -> TextureScaleMode -> IO (Either SDLError ())
blitSurfaceScaled src sr dst dr mode =
  unsafeWithSurfacePtr "SDL_BlitSurfaceScaled" src $ \s =>
    unsafeWithSurfacePtr "SDL_BlitSurfaceScaled" dst $ \d =>
      case scaleTag mode of
        Left err => pure (Left err)
        Right tag => withRect sr $ \ws, sx, sy, sw, sh =>
          withRect dr $ \wd, dx, dy, dw, dh =>
            check "SDL_BlitSurfaceScaled" (prim__blitSurfaceScaled s d ws sx sy sw sh wd dx dy dw dh tag)

||| Flips pixels in place. FlipBoth performs two successive flips.
|||
export
flipSurface : Surface -> TextureFlip -> IO (Either SDLError ())
flipSurface surface flip = unsafeWithSurfacePtr "SDL_FlipSurface" surface $ \ptr =>
  let tag : Bits32 = case flip of
                      NoFlip => 0
                      FlipHorizontal => 1
                      FlipVertical => 2
                      FlipBoth => 3
   in check "SDL_FlipSurface" (prim__flipSurface ptr tag)

||| Changes the run-length encoding acceleration hint.
|||
export
setSurfaceRLE : Surface -> Bool -> IO (Either SDLError ())
setSurfaceRLE surface enabled = unsafeWithSurfacePtr "SDL_SetSurfaceRLE" surface $ \ptr =>
  check "SDL_SetSurfaceRLE" (prim__setSurfaceRLE ptr (if enabled then 1 else 0))

||| Queries the RLE acceleration hint.
|||
export
surfaceHasRLE : Surface -> IO (Either SDLError Bool)
surfaceHasRLE surface = unsafeWithSurfacePtr "SDL_SurfaceHasRLE" surface $ \ptr =>
  Right . (/= 0) <$> primIO (prim__surfaceHasRLE ptr)

||| Resolves a standard blend mode using the installed headers.
|||
private
blendTag : BlendMode -> Bits32
blendTag BlendNone = 0
blendTag AlphaBlend = 1
blendTag AdditiveBlend = 2
blendTag ModulateBlend = 3
blendTag MultiplyBlend = 4
blendTag PremultipliedBlend = 5
blendTag PremultipliedAdd = 6

||| Changes the surface blend policy for subsequent blits.
|||
export
setSurfaceBlendMode : Surface -> BlendMode -> IO (Either SDLError ())
setSurfaceBlendMode surface mode = unsafeWithSurfacePtr "SDL_SetSurfaceBlendMode" surface $ \ptr => do
  code <- primIO (prim__blendMode (blendTag mode))
  check "SDL_SetSurfaceBlendMode" (prim__setSurfaceBlendMode ptr code)

||| Queries the native surface blend mode.
|||
export
getSurfaceBlendMode : Surface -> IO (Either SDLError BlendModeCode)
getSurfaceBlendMode surface = unsafeWithSurfacePtr "SDL_GetSurfaceBlendMode" surface $ \ptr =>
  withSnapshot "SDL_GetSurfaceBlendMode" (prim__surfaceBlendMode ptr)
    (\p => MkBlendModeCode . cast <$> primIO (prim__snapshotInt p 0))

||| Changes the surface RGB modulation for subsequent blits.
|||
export
setSurfaceColorMod : Surface -> Bits8 -> Bits8 -> Bits8 -> IO (Either SDLError ())
setSurfaceColorMod surface r g b = unsafeWithSurfacePtr "SDL_SetSurfaceColorMod" surface $ \ptr =>
  check "SDL_SetSurfaceColorMod" (prim__setSurfaceColorMod ptr r g b)

||| Returns the RGB modulation channels with alpha set to 255.
|||
export
getSurfaceColorMod : Surface -> IO (Either SDLError Color)
getSurfaceColorMod surface = unsafeWithSurfacePtr "SDL_GetSurfaceColorMod" surface $ \ptr =>
  withSnapshot "SDL_GetSurfaceColorMod" (prim__surfaceColorMod ptr) unsafeReadRGBA

||| Sets the alpha modulation for subsequent blits.
|||
export
setSurfaceAlphaMod : Surface -> Bits8 -> IO (Either SDLError ())
setSurfaceAlphaMod surface alpha = unsafeWithSurfacePtr "SDL_SetSurfaceAlphaMod" surface $ \ptr =>
  check "SDL_SetSurfaceAlphaMod" (prim__setSurfaceAlphaMod ptr alpha)

||| Queries the alpha modulation.
|||
export
getSurfaceAlphaMod : Surface -> IO (Either SDLError Bits8)
getSurfaceAlphaMod surface = unsafeWithSurfacePtr "SDL_GetSurfaceAlphaMod" surface $ \ptr =>
  withSnapshot "SDL_GetSurfaceAlphaMod" (prim__surfaceAlphaMod ptr) (\p => cast <$> primIO (prim__snapshotInt p 0))

||| Sets a mapped color key, or disables it with Nothing.
|||
export
setSurfaceColorKey : Surface -> Maybe Bits32 -> IO (Either SDLError ())
setSurfaceColorKey surface key = unsafeWithSurfacePtr "SDL_SetSurfaceColorKey" surface $ \ptr =>
  check "SDL_SetSurfaceColorKey" $ case key of
    Nothing => prim__setSurfaceColorKey ptr 0 0
    Just value => prim__setSurfaceColorKey ptr 1 value

||| Reads the optional mapped color key. No key is not an error.
|||
export
getSurfaceColorKey : Surface -> IO (Either SDLError (Maybe Bits32))
getSurfaceColorKey surface = unsafeWithSurfacePtr "SDL_GetSurfaceColorKey" surface $ \ptr =>
  withSnapshot "SDL_GetSurfaceColorKey" (prim__surfaceColorKey ptr) $ \p => do
    enabled <- primIO (prim__snapshotInt p 0)
    value <- primIO (prim__snapshotInt p 1)
    pure (if enabled == 0 then Nothing else Just (cast value))

||| Reads the native colorspace metadata.
|||
export
getSurfaceColorspace : Surface -> IO (Either SDLError Colorspace)
getSurfaceColorspace surface = unsafeWithSurfacePtr "SDL_GetSurfaceColorspace" surface $ \ptr =>
  Right . MkColorspace <$> primIO (prim__surfaceColorspace ptr)

||| Changes colorspace metadata without converting the pixel data.
|||
export
setSurfaceColorspace : Surface -> Colorspace -> IO (Either SDLError ())
setSurfaceColorspace surface (MkColorspace code) = unsafeWithSurfacePtr "SDL_SetSurfaceColorspace" surface $ \ptr =>
  check "SDL_SetSurfaceColorspace" (prim__setSurfaceColorspace ptr code)

||| Creates an owned palette reference of a checked size.
|||
export
withPalette : Nat -> (Palette -> IO (Either SDLError a)) -> IO (Either SDLError a)
withPalette count action =
  if count == 0 || count > 2147483647
     then pure (Left (MkSDLError "SDL_CreatePalette" "Invalid palette size"))
     else withResource (acquire "SDL_CreatePalette" (prim__createPalette (cast count)))
                       (\ptr => primIO (prim__destroyPalette ptr)) (action . MkPalette)

||| Reads one palette entry within its native bounds.
|||
export
getPaletteColor : Palette -> Nat -> IO (Either SDLError Color)
getPaletteColor (MkPalette resource) index = useResource "palette color" resource $ \ptr =>
  if index > 2147483647 then pure (Left (MkSDLError "palette color" "Index out of bounds"))
     else withSnapshot "palette color" (prim__paletteColor ptr (cast index)) unsafeReadRGBA

||| Changes one palette entry within its native bounds.
|||
export
setPaletteColor : Palette -> Nat -> Color -> IO (Either SDLError ())
setPaletteColor (MkPalette resource) index (MkColor r g b a) = useResource "SDL_SetPaletteColors" resource $ \ptr =>
  if index > 2147483647 then pure (Left (MkSDLError "SDL_SetPaletteColors" "Index out of bounds"))
     else check "SDL_SetPaletteColors" (prim__setPaletteColor ptr (cast index) r g b a)

||| Returns a copied snapshot of all palette entries.
|||
export
getPaletteColors : Palette -> IO (Either SDLError (List Color))
getPaletteColors palette@(MkPalette resource) = useResource "palette colors" resource $ \ptr => do
  count <- primIO (prim__paletteCount ptr)
  collectChecked (cast count) 0 (\i => getPaletteColor palette (cast i))

||| Attaches a palette to a surface. SDL retains its own independent reference.
|||
export
setSurfacePalette : Surface -> Palette -> IO (Either SDLError ())
setSurfacePalette surface (MkPalette resource) = unsafeWithSurfacePtr "SDL_SetSurfacePalette" surface $ \ptr =>
  useResource "SDL_SetSurfacePalette" resource $ \palette =>
    check "SDL_SetSurfacePalette" (prim__setSurfacePalette ptr palette)

||| Copies all colors from a surface palette. No attached palette yields an empty list.
|||
export
getSurfacePaletteColors : Surface -> IO (Either SDLError (List Color))
getSurfacePaletteColors surface = unsafeWithSurfacePtr "SDL_GetSurfacePalette" surface $ \ptr => do
  count <- primIO (prim__surfacePaletteCount ptr)
  collectChecked (cast count) 0 $ \i =>
    withSnapshot "surface palette color" (prim__surfacePaletteColor ptr (cast i)) unsafeReadRGBA

||| Copies whole surface rows between a live byte buffer and a live surface.
|||
private
copyRows : {n : Nat} -> Bool -> Surface -> ByteBuffer n -> Int32 -> IO (Either SDLError ())
copyRows upload surface buffer pitch = unsafeWithSurfacePtr "surface pixel copy" surface $ \ptr =>
  unsafeWithBufferPtr "surface pixel copy" buffer $ \bytes =>
    let length : Bits64 = cast n
     in if the Nat (cast length) /= n
           then pure (Left (MkSDLError "surface pixel copy" "Buffer length exceeds 64 bits"))
           else check "surface pixel copy" (prim__surfaceCopyRows ptr bytes length (cast pitch) (if upload then 1 else 0))

||| Uploads whole byte-addressable surface rows from a buffer with an explicit pitch.
||| FourCC and sub-byte indexed layouts require specialized access and are rejected.
|||
export
writeSurfacePixels : {n : Nat} -> Surface -> ByteBuffer n -> Int32 -> IO (Either SDLError ())
writeSurfacePixels = copyRows True

||| Downloads whole byte-addressable surface rows into a buffer with an explicit pitch.
||| Padding bytes are left unchanged.
|||
export
readSurfacePixels : {n : Nat} -> Surface -> ByteBuffer n -> Int32 -> IO (Either SDLError ())
readSurfacePixels = copyRows False

||| Creates an independent surface from copied byte-addressable pixel rows.
||| The buffer is never retained as the surface backing memory.
|||
export
withSurfaceFromPixels : {n : Nat} -> Size -> SurfaceFormat -> ByteBuffer n -> Int32 ->
                        (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
withSurfaceFromPixels size format bytes pitch action = withSurface size format $ \surface => do
  result <- writeSurfacePixels surface bytes pitch
  case result of
    Left err => pure (Left err)
    Right () => action surface

||| Premultiplies the surface alpha in place, optionally using linear light.
|||
export
premultiplySurfaceAlpha : Surface -> Bool -> IO (Either SDLError ())
premultiplySurfaceAlpha surface linear = unsafeWithSurfacePtr "SDL_PremultiplySurfaceAlpha" surface $ \ptr =>
  check "SDL_PremultiplySurfaceAlpha" (prim__premultiplySurfaceAlpha ptr (if linear then 1 else 0))

||| Converts pixel format and colorspace into a new surface without a supplied palette.
|||
export
withColorspaceConvertedSurface : Surface -> SurfaceFormat -> Colorspace ->
                                 (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
withColorspaceConvertedSurface surface format (MkColorspace colorspace) action =
  unsafeWithSurfacePtr "SDL_ConvertSurfaceAndColorspace" surface $ \ptr => do
    MkPixelFormat code <- surfaceFormatCode format
    unsafeWithOwnedSurface "SDL_ConvertSurfaceAndColorspace"
                           (prim__convertSurfaceColorspace ptr code colorspace) action
