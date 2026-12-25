# Windows, displays and video management

The desktop window API is available through `SDL3.Window`, display
queries through `SDL3.Display`, and video configuration through
`SDL3.Video`. Both logical and physical dimensions use the signed
32-bit `Size` type. They differ on high-density displays.

## Initialization and lifetime

Call `prepareMain` once from the process's initial native thread.

```idris
withVideo : IO (Either SDLError a) -> IO (Either SDLError a)

withWindow :
     WindowConfig
  -> (Window -> IO (Either SDLError a))
  -> IO (Either SDLError a)
```

Every `withWindow` acquires an additional video subsystem reference,
so it also works without an outer `withVideo`. SDL destroys the window
before the reference is released. An aliased window handle returned by
the callback is closed, and subsequent operations reject it. Calling
shutdown while managed scopes remain active returns an error.

```mermaid
flowchart TD
    A[prepareMain] --> B[Acquire video reference]
    B --> C[Create SDL window]
    C --> D[Scoped Idris action]
    D --> E[Invalidate aliased handles]
    E --> F[Destroy window]
    F --> G[Release video reference]
```

The underlying model is [runtime-checked scoped ownership](ResourceManagement.md).
It is not a linear uniqueness proof and does not guarantee
cleanup on fatal runtime exceptions or process termination.

## API coverage

| Module | Operations |
| --- | --- |
| Video | Drivers, video lifetime, screen saver, system theme |
| Display | Enumeration, names, bounds, usable bounds, scale, orientation, point and rectangle lookup |
| Display | Desktop/current/fullscreen modes and closest mode selection |
| Window | Scoped creation, IDs, enumeration, titles, flags |
| Window | Logical/pixel sizes, position, centering, size and aspect limits |
| Window | Safe area, borders, opacity, density, scale, native pixel format |
| Window | Show, hide, raise, minimize, maximize, restore and sync |
| Window | Resizability, decoration, focusability, always-on-top and grabs |
| Window | Desktop and exclusive fullscreen mode selection |

`WindowFlag` contains both creation options and state flags. Window
creation accepts supported top-level creation options only. Existing
native state and unknown future bits can be inspected through
`WindowFlags`.

## Display snapshots

Display and window IDs are separate types. A display may be disconnected
and an ID may cease to refer to a live display. SDL operations that
report failure return an SDLError. No public lookup creates an owned
window from an ID.

`DisplayMode` is a copied Idris2 record. Native pointers, including the
private internal pointer within SDL_DisplayMode, never escape the
decoder. Desktop and current mode pointers are borrowed only during
decoding. Fullscreen lists are SDL allocations and are freed once, not
individually at each borrowed element.

```idris
getFullscreenDisplayModes :
     DisplayID -> IO (Either SDLError (List DisplayMode))

getClosestFullscreenDisplayMode :
     ModeRequest -> IO (Either SDLError DisplayMode)
```

The mode request specifies desired pixel dimensions, refresh rate and
whether to include high-density modes. A zero refresh rate requests the
desktop refresh rate. The current conservative input validation limits
positive refresh rates and aspect ratios to one million.

To set exclusive fullscreen, choose a request for the target display.
The shim resolves it to a fresh SDL mode just before the setter call.
Selecting a mode and entering fullscreen are deliberately separate
operations. For example:

```idris
setWindowFullscreenMode window
  (ExclusiveFullscreen (MkModeRequest display (MkSize 1920 1080) 60 False))
setWindowFullscreen window True
```

To select borderless desktop fullscreen instead, use DesktopFullscreen.
Window manager changes are requests and can be asynchronous or refused.
Use syncWindow when supported and query dimensions or flags afterward
rather than assuming a setter's requested values are already applied.

## Testing

```sh
make test
```

For a display-server-independent run:

```sh
SDL_VIDEO_DRIVER=dummy make test
```

The dummy driver does not exercise actual compositor, display hotplug,
fullscreen switching, high-DPI backing scale or focus. Native desktop
verification on Cocoa and Linux remains necessary.

```sh
pack run sdl3-window-example
```

The window example displays a window briefly and prints its sizes.
See [Events.md](Events.md) for event loops and [Rendering.md](Rendering.md)
for drawing.

## Limitations

Renderer VSync is covered in [Rendering.md](Rendering.md). See
[Events.md](Events.md) for window and display change events.
The managed video API does not expose:

- Window-surface VSync controls.
- Native window handles, graphics contexts, popups, parent-child
  windows and property-based native window creation.
- Platform-specific display properties, HDR metadata, ICC profiles,
  custom hit-test callbacks and other advanced SDL video APIs.

References:

- https://wiki.libsdl.org/SDL3/CategoryVideo
- https://wiki.libsdl.org/SDL3/SDL_DisplayMode
- https://wiki.libsdl.org/SDL3/SDL_GetFullscreenDisplayModes
- https://wiki.libsdl.org/SDL3/SDL_SetWindowFullscreenMode
