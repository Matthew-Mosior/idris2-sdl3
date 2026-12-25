# Surfaces and pixel management

SDL3.Surface provides CPU-side image data and palette ownership. SDL3.Pixels
provides named native pixel formats, copied format metadata, color mapping
and checked buffer conversion. Both are accessible through SDL3.

## Resource model

```idris
withSurface :
     Size
  -> SurfaceFormat
  -> (Surface -> IO (Either SDLError a))
  -> IO (Either SDLError a)
```

Surface and Palette are opaque handles with shared runtime-checked
resource slots. All managed calls follow the existing main-thread policy.
The action may return success or failure, and its resource is released
before returning. Escaped aliases are invalidated. The usual limitations
on arbitrary runtime exceptions and raw native interop still apply.

Surfaces can exist without a window or renderer. The only raw pointer
bridges, unsafeWithSurfacePtr and unsafeWithOwnedSurface, are explicitly
unsafe: never retain, destroy or adopt a borrowed native pointer. Pixel
metadata and RGBA snapshots are copied instead of exposing cache pointers.

## Formats and colorspaces

SurfaceFormat includes the six renderer PackedPixelFormat values via
Packed, plus indexed 1/2/4/8-bit formats, common 8/16/32-bit RGB formats,
64/128-bit RGBA formats, and selected packed/planar YUV format identifiers.
NativeFormat accepts a PixelFormat code for other SDL formats.

surfaceFormatCode resolves names through the installed SDL headers.
getPixelFormatName and getPixelFormatInfo copy SDL's format name,
bits per pixel, storage bytes per pixel, RGBA masks and layout flags.
A format being named does not imply SDL supports every operation on it.
FourCC formats, for example, may not have ordinary pixel format details.

mapPixelRGBA and unmapPixelRGBA support non-indexed packed formats whose
native storage fits 32 bits. For indexed colors, use mapSurfaceRGBA
with an attached palette. readSurfacePixel and writeSurfacePixel use
SDL's per-pixel RGBA conversion API and check coordinates. These are
diagnostic or low-volume operations, not the preferred hot path.

NamedColorspace supports sRGB, linear sRGB, HDR10, JPEG and limited/full
BT.601, BT.709 and BT.2020. colorspaceCode resolves the native value.
setSurfaceColorspace changes metadata only. For an actual conversion,
use withColorspaceConvertedSurface (no supplied target palette).
premultiplySurfaceAlpha supports SDL's optional linear-light calculation.

## Whole-row memory operations

```idris
writeSurfacePixels :
     {n : Nat}
  -> Surface
  -> ByteBuffer n
  -> Int32
  -> IO (Either SDLError ())
```

readSurfacePixels is the inverse. Both accept a buffer pitch in bytes,
which may differ from the native surface pitch. The shim verifies both
pitches, the buffer length, representability, and the actual native
surface format. It locks SDL's surface, copies only the pixel bytes of
each row and unlocks on all post-lock return paths. Padding is not copied
and readback leaves destination padding unchanged.

The buffer must include pitch bytes for every row, even the last.
Byte-addressable indexed formats are supported by the raw row copy.
Sub-byte indexed and FourCC (including planar YUV) layouts are rejected
rather than assuming a one-plane layout. Higher precision byte-addressable
formats can be copied as raw bytes where SDL provides format details.

withSurfaceFromPixels allocates a new owned surface and copies its pixels
from a live ByteBuffer. It does not borrow the caller's buffer as backing
storage. convertPixelBuffer invokes SDL_ConvertPixels on distinct,
length-checked buffers with explicit input/output pitches, for non-indexed
packed formats with up to four storage bytes. 16-bit and 32-bit word
pitches must be aligned. Aliases of the same buffer are rejected.

## Surface and palette operations

- withSurface, withSurfaceFromPixels, withDuplicateSurface,
  withConvertedSurface, withScaledSurface, withColorspaceConvertedSurface
- withBMPSurface, saveSurfaceBMP
- getSurfaceInfo, read/writeSurfacePixel, read/writeSurfacePixels,
  mapSurfaceRGBA
- fillSurface, fillSurfacePixel, blitSurface, blitSurfaceScaled
- get/setSurfaceClipRect, flipSurface
- get/setSurfaceBlendMode, get/setSurfaceColorMod, get/setSurfaceAlphaMod,
  get/setSurfaceColorKey, setSurfaceRLE, surfaceHasRLE
- get/setSurfaceColorspace, premultiplySurfaceAlpha
- withPalette, getPaletteColor, setPaletteColor, getPaletteColors,
  setSurfacePalette, getSurfacePaletteColors

Unscaled blits accept a source rectangle and a destination point.
Scaled blits accept both source and destination rectangles and filtering.
SDL clips the blit to the participating surfaces. Self-blits are explicitly
rejected by this API. setSurfaceClipRect returns Right False for an empty
intersection, which is not an SDL failure. No rectangle selects the
whole surface or resets clipping, according to the operation.

SDL retains a palette reference when it is attached to a surface. Closing
the original Palette scope invalidates its Idris alias without releasing
the surface's retained reference. The managed attachment requires a
palette covering every possible index of the surface format (256 entries
for Index8, 16 for Index4, etc.). Querying surface palette colors returns
a copied list, empty when no palette is attached.

## Renderer interoperability

```mermaid
flowchart TD
    B[ByteBuffer n] <-->|checked row copy| S[Owned CPU Surface]
    S -->|format or scale conversion| C[New Surface]
    C -->|withTextureFromSurface| T[Static Texture]
    T --> R[Renderer]
    R -->|withRenderReadback| RS[New CPU Surface]
```

withTextureFromSurface creates an independent static texture, without
transferring the surface's ownership. SDL can choose a different texture
format, so query getTexturePixelFormat before issuing packed texture updates.

withRenderReadback reads the current target into an independently owned,
scoped Surface. Call before presenting a window frame. The optional rectangle
selects the area, clipped to SDL's current viewport. No rectangle selects
the whole viewport. Readback can be expensive.

## Examples and tests

```sh
pack remove sdl3
pack install sdl3
cd test
pack cleanbuild && pack run
```

From the repository root:

```sh
pack run sdl3-surface-example
SDL_VIDEO_DRIVER=dummy make test
```

The example fills and blits CPU surfaces, converts to another format,
creates a texture and displays the composition. Native and Idris tests
cover actual pixel values, stride validation, format conversion, palette
reference retention, bounds, clipping, resource invalidation, and
rendering round trips.

## Limitations

Zero-copy foreign pixel backing, mutable native pointer views, specialized
planar YUV buffer operations, indexed destination conversion with a
supplied palette, full HDR metadata, surface alternate images,
asynchronous image I/O and SDL_image integration remain deferred.
BMP file I/O is included, but the disk round trip is not tested here.

References:
- https://wiki.libsdl.org/SDL3/CategorySurface
- https://wiki.libsdl.org/SDL3/CategoryPixels
- https://wiki.libsdl.org/SDL3/SDL_SetSurfacePalette
- https://wiki.libsdl.org/SDL3/SDL_ConvertPixels
- https://wiki.libsdl.org/SDL3/SDL_CreateTextureFromSurface
- https://wiki.libsdl.org/SDL3/SDL_RenderReadPixels
