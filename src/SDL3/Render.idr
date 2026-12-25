module SDL3.Render

import SDL3.Error
import SDL3.App
import SDL3.Raw
import SDL3.Window
import SDL3.Memory
import SDL3.Surface
import SDL3.Internal.Resource
import SDL3.Internal.Video
import public SDL3.Render.Types

%default total

||| A scoped renderer that must be destroyed before its window.
|||
export
data Renderer : Type where
  MkRenderer : Resource AnyPtr -> Renderer

||| A scoped texture that belongs to exactly one renderer.
|||
export
data Texture : Type where
  MkTexture : Resource AnyPtr -> TextureAccess -> Size -> Texture

||| Executes an operation with a live renderer.
|||
private
useRenderer : String -> Renderer -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
useRenderer op (MkRenderer resource) = useResource op resource

||| Executes an operation with a live texture.
|||
private
useTexture : String -> Texture -> (AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
useTexture op (MkTexture resource _ _) = useResource op resource

||| Validates both handles and their native ownership relationship.
|||
private
usePair : String -> Renderer -> Texture -> (AnyPtr -> AnyPtr -> IO (Either SDLError a)) -> IO (Either SDLError a)
usePair op renderer texture action = useRenderer op renderer $ \r =>
  useTexture op texture $ \t => do
    same <- primIO (prim__textureBelongsTo r t)
    if same /= 0 then action r t
       else pure (Left (MkSDLError op "Texture belongs to another renderer"))

||| Acquires a native pointer, capturing SDL's error if allocation fails.
|||
private
acquirePointer : String -> PrimIO AnyPtr -> IO (Either SDLError AnyPtr)
acquirePointer op action = do
  ptr <- primIO action
  missing <- primIO (prim__isNull ptr)
  if missing /= 0 then Left <$> failure op else pure (Right ptr)

||| Creates a renderer within a live window scope on the main thread.
||| SDL rejects unsupported drivers and duplicate renderers for a window.
|||
export
withRenderer : Window -> RendererDriver -> (Renderer -> IO (Either SDLError a)) -> IO (Either SDLError a)
withRenderer windowHandle driver action =
  unsafeWithWindowPtr "SDL_CreateRenderer" windowHandle $ \window =>
    let acquire = case driver of
                    Automatic => prim__createRenderer window 1 ""
                    Named name => prim__createRenderer window 0 name
     in withResource (acquirePointer "SDL_CreateRenderer" acquire)
                     (\ptr => primIO (prim__destroyRenderer ptr))
                     (action . MkRenderer)

||| Lists compiled rendering drivers, not necessarily available at runtime.
|||
export
getRenderDrivers : IO (Either SDLError (List String))
getRenderDrivers = do
  main <- requireMainThread "SDL_GetRenderDriver"
  case main of
    Left err => pure (Left err)
    Right () => do
      count <- primIO prim__renderDriverCount
      if count < 0 then Left <$> failure "SDL_GetNumRenderDrivers"
         else collectChecked (cast count) 0 $ \index =>
           checkedString "SDL_GetRenderDriver" (prim__renderDriver (cast index))

||| Maps a packed format to the stable native shim tag.
|||
private
formatTag : PackedPixelFormat -> Bits32
formatTag RGBA32 = 0
formatTag BGRA32 = 1
formatTag ARGB32 = 2
formatTag ABGR32 = 3
formatTag RGB24 = 4
formatTag BGR24 = 5

||| Resolves the native pixel format from the installed SDL headers.
|||
export
packedPixelFormatCode : PackedPixelFormat -> IO Bits32
packedPixelFormatCode format = primIO (prim__packedPixelFormat (formatTag format))

||| Maps a texture access mode to the stable native shim tag.
|||
private
accessTag : TextureAccess -> Bits32
accessTag Static = 0
accessTag Streaming = 1
accessTag Target = 2

||| Creates a texture in the scope of its owning renderer.
|||
export
withTexture : Renderer -> TextureConfig -> (Texture -> IO (Either SDLError a)) -> IO (Either SDLError a)
withTexture renderer config@(MkTextureConfig format access size@(MkSize w h)) action =
  useRenderer "SDL_CreateTexture" renderer $ \ptr =>
    if positiveSize size
       then do
         nativeFormat <- packedPixelFormatCode format
         withResource (acquirePointer "SDL_CreateTexture"
                         (prim__createTexture ptr nativeFormat (accessTag access) (cast w) (cast h)))
                      (\t => primIO (prim__destroyTexture t))
                      (\resource => action (MkTexture resource access size))
       else pure (Left (MkSDLError "SDL_CreateTexture" "Invalid texture dimensions"))

||| Decodes a two-element double snapshot.
|||
private
readDoubles : AnyPtr -> IO (Double, Double)
readDoubles ptr = do
  x <- primIO (prim__snapshotDouble ptr 0)
  y <- primIO (prim__snapshotDouble ptr 1)
  pure (x, y)

||| Decodes a subpixel point snapshot.
|||
private
readFPoint : AnyPtr -> IO FPoint
readFPoint ptr = do
  (x, y) <- readDoubles ptr
  pure (MkFPoint x y)

||| Decodes a four-channel color snapshot.
|||
private
readColor : AnyPtr -> IO Color
readColor ptr = do
  r <- primIO (prim__snapshotInt ptr 0)
  g <- primIO (prim__snapshotInt ptr 1)
  b <- primIO (prim__snapshotInt ptr 2)
  a <- primIO (prim__snapshotInt ptr 3)
  pure (MkColor (cast r) (cast g) (cast b) (cast a))

||| Decodes a native blend code snapshot without discarding unknown flags.
|||
private
readBlend : AnyPtr -> IO BlendModeCode
readBlend ptr = MkBlendModeCode . cast <$> primIO (prim__snapshotInt ptr 0)

||| Maps a blend mode to a native shim tag.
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

||| Resolves a standard native blend code for comparison with queried state.
|||
export
blendModeCode : BlendMode -> IO BlendModeCode
blendModeCode mode = MkBlendModeCode <$> primIO (prim__blendMode (blendTag mode))

||| Sets the current renderer draw color.
|||
export
setRenderDrawColor : Renderer -> Color -> IO (Either SDLError ())
setRenderDrawColor renderer (MkColor r g b a) = useRenderer "SDL_SetRenderDrawColor" renderer $ \ptr =>
  check "SDL_SetRenderDrawColor" (prim__setRenderDrawColor ptr r g b a)

||| Sets a standard renderer draw blend mode.
|||
export
setRenderDrawBlendMode : Renderer -> BlendMode -> IO (Either SDLError ())
setRenderDrawBlendMode renderer mode = useRenderer "SDL_SetRenderDrawBlendMode" renderer $ \ptr => do
  MkBlendModeCode code <- blendModeCode mode
  check "SDL_SetRenderDrawBlendMode" (prim__setRenderDrawBlendMode ptr code)

||| Sets a standard texture blend mode.
|||
export
setTextureBlendMode : Texture -> BlendMode -> IO (Either SDLError ())
setTextureBlendMode texture mode = useTexture "SDL_SetTextureBlendMode" texture $ \ptr => do
  MkBlendModeCode code <- blendModeCode mode
  check "SDL_SetTextureBlendMode" (prim__setTextureBlendMode ptr code)

||| Draws a point at subpixel precision.
|||
export
renderPoint : Renderer -> FPoint -> IO (Either SDLError ())
renderPoint renderer (MkFPoint x y) = useRenderer "SDL_RenderPoint" renderer $ \ptr =>
  check "SDL_RenderPoint" (prim__renderPoint ptr x y)

||| Draws a line between two subpixel points.
|||
export
renderLine : Renderer -> FPoint -> FPoint -> IO (Either SDLError ())
renderLine renderer (MkFPoint x y) (MkFPoint x2 y2) = useRenderer "SDL_RenderLine" renderer $ \ptr =>
  check "SDL_RenderLine" (prim__renderLine ptr x y x2 y2)

||| Encodes an optional rectangle for a native call.
|||
private
withFRect : Maybe FRect -> (Bits32 -> Double -> Double -> Double -> Double -> a) -> a
withFRect Nothing f = f 1 0 0 0 0
withFRect (Just (MkFRect x y w h)) f = f 0 x y w h

||| Encodes an optional integer rectangle for a native call.
|||
private
withRect : Maybe Rect -> (Bits32 -> Int64 -> Int64 -> Int64 -> Int64 -> a) -> a
withRect Nothing f = f 1 0 0 0 0
withRect (Just (MkRect x y w h)) f = f 0 (cast x) (cast y) (cast w) (cast h)

||| Changes the render coordinate scale.
|||
export
setRenderScale : Renderer -> FPoint -> IO (Either SDLError ())
setRenderScale renderer (MkFPoint x y) = useRenderer "SDL_SetRenderScale" renderer $ \ptr =>
  check "SDL_SetRenderScale" (prim__setRenderScale ptr x y)

||| Sets the logical presentation mode, or disables logical resolution.
|||
export
setRenderLogicalPresentation : Renderer -> LogicalPresentation -> IO (Either SDLError ())
setRenderLogicalPresentation renderer Disabled = useRenderer "SDL_SetRenderLogicalPresentation" renderer $ \ptr =>
  check "SDL_SetRenderLogicalPresentation" (prim__setRenderLogicalPresentation ptr 0 0 0)
setRenderLogicalPresentation renderer (UnknownPresentation _) =
  pure (Left (MkSDLError "SDL_SetRenderLogicalPresentation" "Unknown presentation mode"))
setRenderLogicalPresentation renderer (Presented size@(MkSize w h) mode) =
  useRenderer "SDL_SetRenderLogicalPresentation" renderer $ \ptr =>
    if positiveSize size
       then let tag = case mode of
                        Stretch => 1
                        Letterbox => 2
                        Overscan => 3
                        IntegerScale => 4
             in check "SDL_SetRenderLogicalPresentation" (prim__setRenderLogicalPresentation ptr (cast w) (cast h) tag)
       else pure (Left (MkSDLError "SDL_SetRenderLogicalPresentation" "Invalid logical size"))

||| Copies the logical presentation policy from the current target.
|||
private
readPresentation : AnyPtr -> IO LogicalPresentation
readPresentation ptr = do
  size <- readSize ptr
  tag <- primIO (prim__snapshotInt ptr 2)
  pure $ case tag of
    0 => Disabled
    1 => Presented size Stretch
    2 => Presented size Letterbox
    3 => Presented size Overscan
    4 => Presented size IntegerScale
    _ => UnknownPresentation size

||| Sets the synchronization interval. Zero disables and minus one requests adaptive VSync.
|||
export
setRenderVSync : Renderer -> Int32 -> IO (Either SDLError ())
setRenderVSync renderer interval = useRenderer "SDL_SetRenderVSync" renderer $ \ptr =>
  check "SDL_SetRenderVSync" (prim__setRenderVSync ptr (cast interval))

||| Changes texture RGB modulation independently of alpha.
|||
export
setTextureColorMod : Texture -> Bits8 -> Bits8 -> Bits8 -> IO (Either SDLError ())
setTextureColorMod texture r g b = useTexture "SDL_SetTextureColorMod" texture $ \ptr =>
  check "SDL_SetTextureColorMod" (prim__setTextureColorMod ptr r g b)

||| Changes texture alpha modulation.
|||
export
setTextureAlphaMod : Texture -> Bits8 -> IO (Either SDLError ())
setTextureAlphaMod texture alpha = useTexture "SDL_SetTextureAlphaMod" texture $ \ptr =>
  check "SDL_SetTextureAlphaMod" (prim__setTextureAlphaMod ptr alpha)

||| Sets nearest or linear texture filtering.
|||
export
setTextureScaleMode : Texture -> TextureScaleMode -> IO (Either SDLError ())
setTextureScaleMode texture mode = useTexture "SDL_SetTextureScaleMode" texture $ \ptr =>
  case mode of
    Nearest => check "SDL_SetTextureScaleMode" (prim__setTextureScaleMode ptr 0)
    Linear => check "SDL_SetTextureScaleMode" (prim__setTextureScaleMode ptr 1)
    UnknownScaleMode => pure (Left (MkSDLError "SDL_SetTextureScaleMode" "Unknown scale mode"))

||| Returns nearest, linear or an unfamiliar sampling mode.
|||
private
readScaleMode : AnyPtr -> IO TextureScaleMode
readScaleMode ptr = do
  tag <- primIO (prim__snapshotInt ptr 0)
  pure $ case tag of
    0 => Nearest
    1 => Linear
    _ => UnknownScaleMode

||| Returns the RGB modulation channels.
|||
private
readRGB : AnyPtr -> IO (Bits8, Bits8, Bits8)
readRGB ptr = do
  MkColor r g b _ <- readColor ptr
  pure (r, g, b)

||| Validates and uploads packed rows from a live length-indexed buffer.
|||
private
upload : {n : Nat} -> Bool -> Texture -> Maybe Rect -> ByteBuffer n -> Int32 -> IO (Either SDLError ())
upload locked texture@(MkTexture _ access (MkSize tw th)) region buffer pitch =
  let op = if locked then "SDL_LockTexture" else "SDL_UpdateTexture"
      MkRect x y w h = maybe (MkRect 0 0 tw th) id region
      length : Bits64 = cast n
   in useTexture op texture $ \ptr =>
        unsafeWithBufferPtr op buffer $ \pixels =>
          if (locked && accessTag access /= 1) || (the Nat (cast length)) /= n
             then pure (Left (MkSDLError op "Invalid access mode or buffer length"))
             else check op (prim__uploadTexture ptr (cast x) (cast y) (cast w) (cast h)
                                                pixels length (cast pitch) (if locked then 1 else 0))

||| Updates a packed texture region from a byte buffer with a pitch in bytes.
||| Nothing selects the whole texture. The buffer must include pitch bytes for every row.
|||
export
updateTexture : {n : Nat} -> Texture -> Maybe Rect -> ByteBuffer n -> Int32 -> IO (Either SDLError ())
updateTexture = upload False

||| Copies rows through a synchronous write-only streaming texture lock.
||| The native lock is released before this operation returns.
|||
export
uploadStreamingTexture : {n : Nat} -> Texture -> Maybe Rect -> ByteBuffer n -> Int32 -> IO (Either SDLError ())
uploadStreamingTexture = upload True

||| Selects a checked target for a scoped action and restores the original target.
||| Nothing selects the window. Nested target scopes restore in reverse order.
||| If both the action and restoration fail, the action error takes precedence.
|||
export
withRenderTarget : Renderer -> Maybe Texture -> IO (Either SDLError a) -> IO (Either SDLError a)
withRenderTarget renderer target action =
  useRenderer "SDL_SetRenderTarget" renderer $ \ptr => do
    previous <- primIO (prim__renderTarget ptr)
    selected <- the (IO (Either SDLError ())) $ case target of
      Nothing => check "SDL_SetRenderTarget" (prim__setWindowRenderTarget ptr)
      Just texture@(MkTexture _ access _) =>
        if accessTag access == 2
           then usePair "SDL_SetRenderTarget" renderer texture $ \r, t =>
             check "SDL_SetRenderTarget" (prim__setRenderTarget r t)
           else pure (Left (MkSDLError "SDL_SetRenderTarget" "Texture is not a target"))
    case selected of
      Left err => pure (Left err)
      Right () => do
        result <- action
        restored <- check "SDL_SetRenderTarget (restore)" (prim__setRenderTarget ptr previous)
        case result of
          Left err => pure (Left err)
          Right value => pure (map (const value) restored)

||| Copies a texture to the current target. Nothing selects the entire source or destination.
|||
export
renderTexture : Renderer -> Texture -> Maybe FRect -> Maybe FRect -> IO (Either SDLError ())
renderTexture renderer texture source dest = usePair "SDL_RenderTexture" renderer texture $ \r, t =>
  check "SDL_RenderTexture" (withFRect source $ \s, sx, sy, sw, sh =>
    withFRect dest $ \d, dx, dy, dw, dh =>
      prim__renderTexture r t s sx sy sw sh d dx dy dw dh)

||| Maps texture flips to stable native shim tags.
|||
private
flipTag : TextureFlip -> Bits32
flipTag NoFlip = 0
flipTag FlipHorizontal = 1
flipTag FlipVertical = 2
flipTag FlipBoth = 3

||| Copies a texture with rotation and optional flipping.
|||
export
renderTextureRotated : Renderer -> Texture -> Maybe FRect -> Maybe FRect -> TextureTransform -> IO (Either SDLError ())
renderTextureRotated renderer texture source dest (MkTextureTransform angle center flip) =
  usePair "SDL_RenderTextureRotated" renderer texture $ \r, t =>
    let position : (Bits32, FPoint) = case center of
                                      Nothing => (1, MkFPoint 0 0)
                                      Just point => (0, point)
        (flag, MkFPoint x y) = position
     in check "SDL_RenderTextureRotated" (withFRect source $ \s, sx, sy, sw, sh =>
          withFRect dest $ \d, dx, dy, dw, dh =>
            prim__renderTextureRotated r t s sx sy sw sh d dx dy dw dh angle flag x y (flipTag flip))

||| Queries state with SDL_GetRendererName.
|||
export
getRendererName : Renderer -> IO (Either SDLError String)
getRendererName renderer = useRenderer "SDL_GetRendererName" renderer $ \ptr =>
  checkedString "SDL_GetRendererName" (prim__rendererName ptr)

||| Queries state with SDL_GetRenderOutputSize.
|||
export
getRenderOutputSize : Renderer -> IO (Either SDLError Size)
getRenderOutputSize renderer = useRenderer "SDL_GetRenderOutputSize" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderOutputSize" (prim__renderOutputSize ptr) readSize

||| Queries state with SDL_GetCurrentRenderOutputSize.
|||
export
getCurrentRenderOutputSize : Renderer -> IO (Either SDLError Size)
getCurrentRenderOutputSize renderer = useRenderer "SDL_GetCurrentRenderOutputSize" renderer $ \ptr =>
  withSnapshot "SDL_GetCurrentRenderOutputSize" (prim__currentRenderOutputSize ptr) readSize

||| Queries state with SDL_GetRenderDrawColor.
|||
export
getRenderDrawColor : Renderer -> IO (Either SDLError Color)
getRenderDrawColor renderer = useRenderer "SDL_GetRenderDrawColor" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderDrawColor" (prim__renderDrawColor ptr) readColor

||| Queries state with SDL_GetRenderDrawBlendMode.
|||
export
getRenderDrawBlendMode : Renderer -> IO (Either SDLError BlendModeCode)
getRenderDrawBlendMode renderer = useRenderer "SDL_GetRenderDrawBlendMode" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderDrawBlendMode" (prim__renderDrawBlendMode ptr) readBlend

||| Queries state with SDL_GetRenderViewport.
|||
export
getRenderViewport : Renderer -> IO (Either SDLError Rect)
getRenderViewport renderer = useRenderer "SDL_GetRenderViewport" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderViewport" (prim__renderViewport ptr) readRect

||| Queries state with SDL_GetRenderClipRect.
|||
export
getRenderClipRect : Renderer -> IO (Either SDLError Rect)
getRenderClipRect renderer = useRenderer "SDL_GetRenderClipRect" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderClipRect" (prim__renderClipRect ptr) readRect

||| Queries state with SDL_GetRenderSafeArea.
|||
export
getRenderSafeArea : Renderer -> IO (Either SDLError Rect)
getRenderSafeArea renderer = useRenderer "SDL_GetRenderSafeArea" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderSafeArea" (prim__renderSafeArea ptr) readRect

||| Queries state with SDL_GetRenderScale.
|||
export
getRenderScale : Renderer -> IO (Either SDLError FPoint)
getRenderScale renderer = useRenderer "SDL_GetRenderScale" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderScale" (prim__renderScale ptr) readFPoint

||| Queries state with SDL_GetRenderLogicalPresentation.
|||
export
getRenderLogicalPresentation : Renderer -> IO (Either SDLError LogicalPresentation)
getRenderLogicalPresentation renderer = useRenderer "SDL_GetRenderLogicalPresentation" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderLogicalPresentation" (prim__renderLogicalPresentation ptr) readPresentation

||| Queries state with SDL_GetRenderVSync.
|||
export
getRenderVSync : Renderer -> IO (Either SDLError Int32)
getRenderVSync renderer = useRenderer "SDL_GetRenderVSync" renderer $ \ptr =>
  withSnapshot "SDL_GetRenderVSync" (prim__renderVSync ptr) (\p => cast <$> primIO (prim__snapshotInt p 0))

||| Queries state with SDL_GetTextureSize.
|||
export
getTextureSize : Texture -> IO (Either SDLError (Double, Double))
getTextureSize texture = useTexture "SDL_GetTextureSize" texture $ \ptr =>
  withSnapshot "SDL_GetTextureSize" (prim__textureSize ptr) readDoubles

||| Queries state with SDL_GetTextureBlendMode.
|||
export
getTextureBlendMode : Texture -> IO (Either SDLError BlendModeCode)
getTextureBlendMode texture = useTexture "SDL_GetTextureBlendMode" texture $ \ptr =>
  withSnapshot "SDL_GetTextureBlendMode" (prim__textureBlendMode ptr) readBlend

||| Queries state with SDL_GetTextureColorMod.
|||
export
getTextureColorMod : Texture -> IO (Either SDLError (Bits8, Bits8, Bits8))
getTextureColorMod texture = useTexture "SDL_GetTextureColorMod" texture $ \ptr =>
  withSnapshot "SDL_GetTextureColorMod" (prim__textureColorMod ptr) readRGB

||| Queries state with SDL_GetTextureAlphaMod.
|||
export
getTextureAlphaMod : Texture -> IO (Either SDLError Bits8)
getTextureAlphaMod texture = useTexture "SDL_GetTextureAlphaMod" texture $ \ptr =>
  withSnapshot "SDL_GetTextureAlphaMod" (prim__textureAlphaMod ptr) (\p => cast <$> primIO (prim__snapshotInt p 0))

||| Queries state with SDL_GetTextureScaleMode.
|||
export
getTextureScaleMode : Texture -> IO (Either SDLError TextureScaleMode)
getTextureScaleMode texture = useTexture "SDL_GetTextureScaleMode" texture $ \ptr =>
  withSnapshot "SDL_GetTextureScaleMode" (prim__textureScaleMode ptr) readScaleMode

||| Calls SDL_RenderClear on a live renderer.
|||
export
renderClear : Renderer -> IO (Either SDLError ())
renderClear renderer = useRenderer "SDL_RenderClear" renderer $ \ptr =>
  check "SDL_RenderClear" (prim__renderClear ptr)

||| Calls SDL_RenderPresent on a live renderer.
|||
export
renderPresent : Renderer -> IO (Either SDLError ())
renderPresent renderer = useRenderer "SDL_RenderPresent" renderer $ \ptr =>
  check "SDL_RenderPresent" (prim__renderPresent ptr)

||| Calls SDL_FlushRenderer on a live renderer.
|||
export
flushRenderer : Renderer -> IO (Either SDLError ())
flushRenderer renderer = useRenderer "SDL_FlushRenderer" renderer $ \ptr =>
  check "SDL_FlushRenderer" (prim__flushRenderer ptr)

||| Calls SDL_RenderRect. Nothing selects the whole target or resets the state.
|||
export
renderRect : Renderer -> Maybe FRect -> IO (Either SDLError ())
renderRect renderer rect = useRenderer "SDL_RenderRect" renderer $ \ptr =>
  check "SDL_RenderRect" (withFRect rect (prim__renderRect ptr))

||| Calls SDL_RenderFillRect. Nothing selects the whole target or resets the state.
|||
export
renderFillRect : Renderer -> Maybe FRect -> IO (Either SDLError ())
renderFillRect renderer rect = useRenderer "SDL_RenderFillRect" renderer $ \ptr =>
  check "SDL_RenderFillRect" (withFRect rect (prim__renderFillRect ptr))

||| Calls SDL_SetRenderViewport. Nothing selects the whole target or resets the state.
|||
export
setRenderViewport : Renderer -> Maybe Rect -> IO (Either SDLError ())
setRenderViewport renderer rect = useRenderer "SDL_SetRenderViewport" renderer $ \ptr =>
  check "SDL_SetRenderViewport" (withRect rect (prim__setRenderViewport ptr))

||| Calls SDL_SetRenderClipRect. Nothing selects the whole target or resets the state.
|||
export
setRenderClipRect : Renderer -> Maybe Rect -> IO (Either SDLError ())
setRenderClipRect renderer rect = useRenderer "SDL_SetRenderClipRect" renderer $ \ptr =>
  check "SDL_SetRenderClipRect" (withRect rect (prim__setRenderClipRect ptr))

||| Converts coordinates with SDL_RenderCoordinatesFromWindow.
|||
export
renderCoordinatesFromWindow : Renderer -> FPoint -> IO (Either SDLError FPoint)
renderCoordinatesFromWindow renderer (MkFPoint x y) = useRenderer "SDL_RenderCoordinatesFromWindow" renderer $ \ptr =>
  withSnapshot "SDL_RenderCoordinatesFromWindow" (prim__renderCoordinatesFromWindow ptr x y) readFPoint

||| Converts coordinates with SDL_RenderCoordinatesToWindow.
|||
export
renderCoordinatesToWindow : Renderer -> FPoint -> IO (Either SDLError FPoint)
renderCoordinatesToWindow renderer (MkFPoint x y) = useRenderer "SDL_RenderCoordinatesToWindow" renderer $ \ptr =>
  withSnapshot "SDL_RenderCoordinatesToWindow" (prim__renderCoordinatesToWindow ptr x y) readFPoint

||| Queries whether clipping is enabled.
|||
export
renderClipEnabled : Renderer -> IO (Either SDLError Bool)
renderClipEnabled renderer = useRenderer "SDL_RenderClipEnabled" renderer $ \ptr =>
  Right . (/= 0) <$> primIO (prim__renderClipEnabled ptr)

||| Reads one actual pixel of the current target before presentation.
||| Intended for diagnostics and tests, not the rendering hot path.
|||
export
readRenderPixel : Renderer -> Point -> IO (Either SDLError Color)
readRenderPixel renderer (MkPoint x y) = useRenderer "SDL_RenderReadPixels" renderer $ \ptr =>
  if x < 0 || y < 0
     then pure (Left (MkSDLError "SDL_RenderReadPixels" "Negative pixel coordinates"))
     else withSnapshot "SDL_RenderReadPixels" (prim__readRenderPixel ptr (cast x) (cast y)) readColor

||| Writes a validated native vertex.
|||
private
writeVertex : AnyPtr -> Bits32 -> Vertex -> IO (Either SDLError ())
writeVertex ptr index (MkVertex (MkFPoint x y) (MkColor r g b a) (MkFPoint u v)) =
  check "SDL_RenderGeometry" (prim__setVertex ptr index x y r g b a u v)

||| Writes each triangle into an already allocated and checked native array.
|||
private
writeTriangles : AnyPtr -> Bits32 -> List Triangle -> IO (Either SDLError ())
writeTriangles _ _ [] = pure (Right ())
writeTriangles ptr index (MkTriangle a b c :: rest) = do
  first <- writeVertex ptr index a
  case first of
    Left err => pure (Left err)
    Right () => do
      second <- writeVertex ptr (index + 1) b
      case second of
        Left err => pure (Left err)
        Right () => do
          third <- writeVertex ptr (index + 2) c
          case third of
            Left err => pure (Left err)
            Right () => writeTriangles ptr (index + 3) rest

||| Allocates a temporary native vertex array for an unindexed triangle list.
|||
private
withTriangles : List Triangle -> (AnyPtr -> Int64 -> IO (Either SDLError ())) -> IO (Either SDLError ())
withTriangles [] _ = pure (Right ())
withTriangles triangles@(_ :: _) action =
  let count : Nat = length triangles * 3
   in if count > 2147483647
         then pure (Left (MkSDLError "SDL_RenderGeometry" "Too many vertices"))
         else withResource (acquirePointer "SDL_RenderGeometry" (prim__allocateVertices (cast count)))
                           (\ptr => primIO (prim__free ptr)) $ \resource =>
           useResource "SDL_RenderGeometry" resource $ \ptr => do
             written <- writeTriangles ptr 0 triangles
             case written of
               Left err => pure (Left err)
               Right () => action ptr (cast count)

||| Draws unindexed colored or textured triangles in one native draw call.
||| An empty list is a no-op after checking the renderer and optional texture.
|||
export
renderGeometry : Renderer -> Maybe Texture -> List Triangle -> IO (Either SDLError ())
renderGeometry renderer Nothing triangles = useRenderer "SDL_RenderGeometry" renderer $ \ptr =>
  withTriangles triangles $ \vertices, count =>
    check "SDL_RenderGeometry" (prim__renderGeometry ptr vertices count)
renderGeometry renderer (Just texture) triangles = usePair "SDL_RenderGeometry" renderer texture $ \r, t =>
  withTriangles triangles $ \vertices, count =>
    check "SDL_RenderGeometry" (prim__renderTexturedGeometry r t vertices count)

||| Fills a bounded native array, stopping at the first invalid value.
|||
private
writeArray : (AnyPtr -> Bits32 -> a -> IO (Either SDLError ())) -> AnyPtr -> Bits32 -> List a -> IO (Either SDLError ())
writeArray _ _ _ [] = pure (Right ())
writeArray write ptr index (value :: rest) = do
  result <- write ptr index value
  case result of
    Left err => pure (Left err)
    Right () => writeArray write ptr (index + 1) rest

||| Acquires and fills a native rendering array, releasing it after the draw.
|||
private
withArray : String -> (Bits64 -> PrimIO AnyPtr) -> (AnyPtr -> Bits32 -> a -> IO (Either SDLError ())) -> List a -> (AnyPtr -> Int64 -> PrimIO Bits32) -> IO (Either SDLError ())
withArray _ _ _ [] _ = pure (Right ())
withArray op allocate write values@(_ :: _) draw =
  let count : Nat = length values
   in if count > 2147483647
         then pure (Left (MkSDLError op "Too many rendering elements"))
         else withResource (acquirePointer op (allocate (cast count)))
                           (\ptr => primIO (prim__free ptr)) $ \resource =>
           useResource op resource $ \ptr => do
             result <- writeArray write ptr 0 values
             case result of
               Left err => pure (Left err)
               Right () => check op (draw ptr (cast count))

||| Packs a point into a temporary native array.
|||
private
writeNativePoint : AnyPtr -> Bits32 -> FPoint -> IO (Either SDLError ())
writeNativePoint ptr index (MkFPoint x y) =
  check "render point array" (prim__writePoint ptr index x y)

||| Packs a rectangle into a temporary native array.
|||
private
writeNativeRect : AnyPtr -> Bits32 -> FRect -> IO (Either SDLError ())
writeNativeRect ptr index (MkFRect x y w h) =
  check "render rectangle array" (prim__writeRect ptr index x y w h)

||| Draws points in a single native draw call.
|||
export
renderPoints : Renderer -> List FPoint -> IO (Either SDLError ())
renderPoints renderer points = useRenderer "SDL_RenderPoints" renderer $ \ptr =>
  withArray "SDL_RenderPoints" prim__allocatePoints writeNativePoint points (prim__renderPoints ptr)

||| Draws a connected polyline. Fewer than two points are a no-op.
|||
export
renderLines : Renderer -> List FPoint -> IO (Either SDLError ())
renderLines renderer points = useRenderer "SDL_RenderLines" renderer $ \ptr =>
  case points of
    [] => pure (Right ())
    [_] => pure (Right ())
    _ => withArray "SDL_RenderLines" prim__allocatePoints writeNativePoint points (prim__renderLines ptr)

||| Draws rectangle outlines in a single native draw call.
|||
export
renderRects : Renderer -> List FRect -> IO (Either SDLError ())
renderRects renderer rects = useRenderer "SDL_RenderRects" renderer $ \ptr =>
  withArray "SDL_RenderRects" prim__allocateRects writeNativeRect rects (prim__renderRects ptr)

||| Draws filled rectangles in a single native draw call.
|||
export
renderFillRects : Renderer -> List FRect -> IO (Either SDLError ())
renderFillRects renderer rects = useRenderer "SDL_RenderFillRects" renderer $ \ptr =>
  withArray "SDL_RenderFillRects" prim__allocateRects writeNativeRect rects (prim__renderFillRects ptr)

||| Creates an independent static texture copied from a live surface.
||| The native texture format is chosen by SDL and need not match the surface.
|||
export
withTextureFromSurface : Renderer -> Surface -> (Texture -> IO (Either SDLError a)) -> IO (Either SDLError a)
withTextureFromSurface renderer surface action = useRenderer "SDL_CreateTextureFromSurface" renderer $ \r =>
  unsafeWithSurfacePtr "SDL_CreateTextureFromSurface" surface $ \s => do
    info <- getSurfaceInfo surface
    case info of
      Left err => pure (Left err)
      Right (MkSurfaceInfo size _ _) =>
        withResource (acquirePointer "SDL_CreateTextureFromSurface" (prim__createTextureFromSurface r s))
                     (\ptr => primIO (prim__destroyTexture ptr))
                     (\resource => action (MkTexture resource Static size))

||| Reads the current rendering target into a scoped, independently owned surface.
||| Read before presentation. Nothing selects the entire current viewport.
|||
export
withRenderReadback : Renderer -> Maybe Rect -> (Surface -> IO (Either SDLError a)) -> IO (Either SDLError a)
withRenderReadback renderer rect action = useRenderer "SDL_RenderReadPixels" renderer $ \ptr =>
  withRect rect $ \whole, x, y, w, h =>
    unsafeWithOwnedSurface "SDL_RenderReadPixels" (prim__renderReadSurface ptr whole x y w h) action

||| Queries the actual native texture format, which may differ from a source surface.
|||
export
getTexturePixelFormat : Texture -> IO (Either SDLError PixelFormat)
getTexturePixelFormat texture = useTexture "texture pixel format" texture $ \ptr =>
  Right . MkPixelFormat <$> primIO (prim__texturePixelFormat ptr)
