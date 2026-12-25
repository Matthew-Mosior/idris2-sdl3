# Rendering and textures

The public SDL3.Render module provides renderers and textures, drawing
operations, coordinate state and checked pixel uploads. SDL3.Render.Types
contains the configuration and value types. Import SDL3 to use both.

## Resource ownership

Prepare SDL on the initial process thread using `prepareMain`. Create a window,
then a renderer, and then textures within the corresponding renderer
scope. Each operation validates the live resource slot. The resource
scopes destroy textures before the renderer and the renderer before the
window. An escaped alias is invalidated on scope exit, including exit
with a returned error.

```mermaid
flowchart TD
    W[withWindow] --> R[withRenderer]
    R --> T[withTexture]
    T --> A[render or upload]
    T --> B[withRenderTarget]
    B --> C[restore previous target]
    A --> D[destroy texture]
    C --> D
    D --> E[destroy renderer]
    E --> F[destroy window]
```

The managed API checks a texture's renderer identity before drawing or
selecting it as a target. SDL rejects creating more than one renderer
for a window. There is no early manual destruction operation. The
reference model is scoped runtime ownership, not a linear proof, and
arbitrary runtime exceptions remain outside the cleanup guarantee.

Window and ByteBuffer retain their original opaque types. The explicitly
unsafe pointer bridges in SDL3.Window and SDL3.Memory permit the render
implementation to share those resource scopes without exposing constructors.
They are interop escape hatches, not lifetime guarantees. Do not retain,
destroy, free or access out of bounds through the borrowed pointers.

## Renderer

- getRenderDrivers, withRenderer, getRendererName
- getRenderOutputSize, getCurrentRenderOutputSize
- set/getRenderDrawColor, set/getRenderDrawBlendMode
- renderClear, renderPresent, flushRenderer
- renderPoint, renderLine, renderRect, renderFillRect
- renderPoints, renderLines, renderRects, renderFillRects
- renderGeometry for unindexed triangles with vertex colors and optional
  texture coordinates
- set/getRenderViewport, set/getRenderClipRect, renderClipEnabled,
  getRenderSafeArea
- set/getRenderScale, set/getRenderLogicalPresentation
- renderCoordinatesFromWindow, renderCoordinatesToWindow
- set/getRenderVSync, withRenderTarget, readRenderPixel

Automatic allows SDL to choose an appropriate driver. Named "software"
requests its software renderer, useful for CI and reproducible pixel
tests. Other named backends depend on the host's SDL configuration.

FPoint and FRect expose subpixel coordinates using Double. The C shim
rejects nonfinite or out-of-range values before narrowing to SDL float.
For integer viewport or clip rectangles, the native API validates the
rectangle. Nothing either resets the state or selects the entire
target, according to the operation. Native arrays for list drawing are
allocated with overflow checks, filled using validated indexes and freed
after the call. Empty lists are no-ops on a live renderer. A polyline
with fewer than two points also does nothing.

Logical presentation, viewport, clipping and scale belong to the current
render target. Use withRenderTarget to select a target texture or the
window (Nothing), restoring the selected target prior to the scope.
The action error takes precedence if restoration also fails. Such a
failure can leave target state changed, so stop drawing on that renderer
and unwind its scope.

Clear before drawing a frame and present once after drawing to the window.
Never present a texture target. readRenderPixel reads one actual pixel
before presentation by obtaining and immediately destroying an SDL surface.
It is deliberately a diagnostic operation, not a fast readback API.

## Textures

```idris
MkTextureConfig RGBA32 Streaming (MkSize 2 2)
```

Texture access can be Static, Streaming or Target. Supported packed
formats are RGBA32, BGRA32, ARGB32, ABGR32, RGB24 and BGR24. The format
names describe byte order rather than native machine integer layout.
SDL may internally convert unsupported formats. Texture creation and
backend-dependent operations can return SDLError.

```idris
withTexture renderer (MkTextureConfig RGBA32 Streaming (MkSize 2 2)) $ \texture =>
  withBytes 16 $ \pixels =>
    uploadStreamingTexture texture Nothing pixels 8
```

The example uploads zeroed pixels. In an application use writeByte or
your own checked buffer filling code to populate the buffer first.

Both updateTexture and uploadStreamingTexture accept an optional integer
region, a live ByteBuffer n, and its row pitch in bytes. The C shim
checks the actual texture dimensions and packed format, positive pitch,
region bounds, row width, and that the buffer includes pitch bytes for
each row. It also checks conversions to native integer and size_t limits.
The lock-based upload requires Streaming access and copies each row into
SDL's returned pitch while the texture is locked. It always unlocks
before returning. The native pointer is not exposed and no prior texture
contents are assumed to be present in a locked region.

Texture rendering includes normal and rotated copies, optional source and
destination rectangles, rotation around a custom or default center,
horizontal/vertical flips, RGB and alpha modulation, scale filtering, and
blend control. A texture cannot be sampled while it is the active target.

## Example and testing

```sh
pack remove sdl3
pack install sdl3
cd test
pack cleanbuild && pack run
```

From the repository root:

```sh
pack run sdl3-render-example
SDL_VIDEO_DRIVER=dummy make test
```

The example displays a composed frame briefly. The software-renderer
integration tests exercise actual RGBA pixel uploads and triangle
readback, bounds checks, state queries, target restoration (including an
action returning Left), and rejection of use after closure or drawing a
texture on another renderer. The native test also checks padded rows and
reading both rows from a streaming upload.

## Limitations

Indexed geometry and reusable GPU or native array buffers, YUV/planar
uploads, custom blend equations, arbitrary SDL pixel format mappings,
properties-based renderer creation, HDR/color-space controls, GPU API
interop and fast asynchronous readback are not exposed by the managed API. Static textures from live surfaces
and scoped CPU readback surfaces are described in [Surfaces.md](Surfaces.md).
See [Events.md](Events.md) for event processing.

References:
- https://wiki.libsdl.org/SDL3/CategoryRender
- https://wiki.libsdl.org/SDL3/SDL_SetRenderTarget
- https://wiki.libsdl.org/SDL3/SDL_LockTexture
- https://wiki.libsdl.org/SDL3/SDL_RenderGeometry
- https://wiki.libsdl.org/SDL3/SDL_RenderReadPixels
