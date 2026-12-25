# GPU devices, capabilities and swapchains

`SDL3.GPU` is the foundation for SDL3's cross-platform GPU API. It is
re-exported by `SDL3` and works through the existing generated C shim.
The target remains SDL 3.4.0 or later in major version 3. No graphics
SDK or shader compiler is an additional Idris2 dependency. SDL and
the platform still need a usable GPU backend at runtime.

## Discovery and device configuration

`getGPUDrivers` returns the compiled SDL GPU backend names, which
are not a list of physical GPUs and do not establish runtime support.

`gpuSupportsShaderFormats` checks runtime compatibility with an
advertised shader-format set and preferred backend.
`gpuSupportsConfig` probes the complete managed device configuration.
A negative capability result is `Right False`, while invalid managed
configuration or subsystem failures return a structured error.

```idris
let config = defaultGPUDeviceConfig [GPUMSL, GPUMetallib]
withGPUDevice config $ \device =>
  getGPUDeviceInfo device
```

The example configuration advertises Metal formats. Select only the
formats the eventual application can provide. For a platform-independent
capability probe, `portableGPUShaderFormats` lists SPIR-V, DXBC, DXIL,
MSL and metallib. It does not imply that SDL accepts all of them on one
device or provide a shader compiler.

A `GPUDeviceConfig` includes:

- Automatic selection or an explicitly named SDL backend.
- A nonempty list of application-provided shader formats.
- Debug validation, verbose diagnostics and low-power preference.
- Feature requirements for clip distance, depth clamping, indirect
  first-instance drawing and anisotropic sampling.

Default feature requirements follow SDL's defaults. Relaxing a feature
requirement may permit devices that otherwise cannot be created, but
the application must not rely on the disabled feature. These flags are
creation parameters, not a query of all physical hardware capabilities.

Both the support probe and creation path use the same native properties.
The temporary property group is destroyed before an acquired device is
passed to the callback. The managed device scope retains a video
subsystem reference and releases it after destroying the device.

## Device and format capabilities

`getGPUDeviceDriver` returns SDL's selected backend name.
`getGPUDeviceShaderFormats` returns native shader-format bits, preserving
unknown future bits. `hasGPUShaderFormat` tests a portable selector.
`getGPUDeviceInfo` copies the selected backend, shader flags and optional
hardware name and system-driver name, version and information strings.
Those optional values may be absent. The raw device property group
remains SDL-owned and is never destroyed by the high-level interface.

The generated `SDL3.GPU.Formats` module contains 104 named SDL 3.4
texture formats, including normalized and integer formats, floating
point, sRGB, depth/stencil, BC and ASTC compressed formats. Map a
selector with `gpuTextureFormat`, for example:

```idris
format <- gpuTextureFormat GPU_R8G8B8A8_UNORM
gpuTextureSupportsFormat device format GPUTexture2D [GPUColorTarget]
```

`GPUTextureFormat` is an opaque native format value that can also be
returned by swapchain and pixel-format queries. Its numeric code can
be inspected with `gpuTextureFormatCode` but cannot be arbitrarily
constructed through the safe API.

Use `gpuTextureSupportsSampleCount` to check a format for 1x, 2x, 4x
or 8x sampling. Texture usage flags can be combined for capability
queries, although SDL disallows some combinations and some valid
combinations are unsupported by individual hardware. Empty usage lists
are rejected. `gpuTextureTexelBlockSize` returns bytes per texel or
compressed texel block, not the size of an entire image or allocation.

SDL 3.4's GPU/CPU pixel format conversion functions are exposed as
`gpuTextureFormatFromPixelFormat` and `pixelFormatFromGPUTextureFormat`.
They return `Nothing` when a corresponding format does not exist.
See [GPU resources and transfers](GPUResources.md) for texture allocation
and validated image transfer sizes.

## Window claims and swapchain configuration

A window claim creates a swapchain. It is nested inside both a live
device scope and a live window scope.

```idris
withGPUDevice config $ \device =>
  withWindow (MkWindowConfig "GPU demo" (MkSize 640 480) [Resizable]) $ \window =>
    withGPUWindow device window $ \claim => do
      format <- getGPUSwapchainTextureFormat claim
      case format of
        Left err => pure (Left err)
        Right fmt => setGPUSwapchainConfig claim defaultGPUSwapchainConfig
```

SDL starts each new claim in SDR composition and VSYNC presentation.
The managed claim has a separate invalidatable resource slot. The
native shim records exclusive managed ownership on the window,
rejecting duplicate GPU claims and coexistence with an SDL renderer.
The renderer creation shim likewise rejects an active managed GPU claim.
This guard covers the managed library and does not arbitrate independent
native callers using the SDL C API directly. Release clears the marker
and destroys SDL's claim before either parent is destroyed.

The supported composition selectors are:

- GPUSDR, standard dynamic range.
- GPUSDRLinear, sRGB texture encoding with linear shader access.
- GPUHDRExtendedLinear, extended linear HDR.
- GPUHDR10ST2084, HDR10 PQ encoding.

Presentation modes are GPUVSync, GPUImmediate and GPUMailbox.
Only the default SDR and VSYNC modes are universally available.
Use `gpuWindowSupportsComposition`, `gpuWindowSupportsPresentMode`
or `getGPUSwapchainCapabilities` after claiming the window. Individual
support for two selectors does not guarantee their combination.
`setGPUSwapchainConfig` checks the individual capabilities and then
lets SDL validate the full combination. It records a new configuration
only when SDL reports success.

`getGPUSwapchainConfig` returns the last successfully requested managed
configuration. It is not a native query, and direct raw changes are not
tracked. `getGPUSwapchainTextureFormat` queries the actual native format.
`getGPUWindowPixelSize` reports the window's pixel dimensions, which
must not be substituted for an acquired swapchain texture's extent.
`getGPUWindowID` uses the existing window identifier type from events.

## Frames in flight and synchronization

`setGPUAllowedFramesInFlight` validates a runtime limit of 1 through 3
before crossing the native integer boundary.
`setGPUFrameLimit` provides only the three valid constructors
`GPUOneFrame`, `GPUTwoFrames` and `GPUThreeFrames`. The limit is
device-wide. SDL stalls and flushes its command queue when changing it.

`waitForGPUIdle` waits for all device work. `waitForGPUSwapchain`
waits for pending presenting command buffers on one claimed window.
Command-buffer acquisition, submission, fences, render passes and
borrowed swapchain textures are covered in [GPU commands](GPUCommands.md).
A borrowed swapchain texture is valid only within its acquiring command
scope.

## Resource guarantees

Managed GPU operations are main-thread-confined, following the existing
window and renderer conventions. A claim is released on either returned
success or structured failure. Escaped device and claim aliases fail
before crossing into native code. `shutdown` rejects live scopes.
Device destruction follows release of all nested claims.

This is runtime-checked scoped ownership, not
a compile-time linear lifetime proof, and cleanup is not guaranteed
after arbitrary exceptions or process termination. The explicit unsafe
pointer bridges are for synchronous FFI extensions. Do not retain, free
or independently reconfigure those resources through raw pointers.

## Validation

The native and Idris2 suites always check backend enumeration, enum
mappings, flag combinations, texel/block sizes and pixel conversion.
The hardware path runs on a desktop video backend when the configured
GPU is available. It checks device metadata, texture capability queries,
frame limits, duplicate claims, renderer exclusion, swapchain
configuration, release and re-claim. The Idris2 tests additionally check
escaped aliases, original returned errors and subsystem release.

SDL's dummy and offscreen video backends skip the hardware path, as does
a failed runtime support probe. Each skip is printed explicitly. A
successful support probe followed by a device or claim failure is a test
failure, not a skip.

For required hardware validation on a desktop backend, set:

```sh
SDL3_TEST_GPU=1 make -C support test
cd test
SDL3_TEST_GPU=1 pack run
```

Run the capability-probe example:

```sh
pack run sdl3-gpu-example
```

The example creates a device and claims a visible window. It prints
capabilities, performs a small GPU buffer round trip and, on Metal,
creates a graphics pipeline from MSL source and presents a triangle.

## Related GPU APIs

- [Resources and transfers](GPUResources.md)
- [Shaders and graphics pipelines](GPUPipeline.md)
- [Command buffers, render passes and presentation](GPUCommands.md)
- [Compute pipelines and compute passes](GPUCompute.md)

## Limitations

The managed API does not expose:

- Backend-specific extension pointers, device creation properties beyond
  the common typed configuration, native graphics interoperability and
  compile-time linear GPU state transitions.

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_CreateGPUDeviceWithProperties
- https://wiki.libsdl.org/SDL3/SDL_GPUSupportsProperties
- https://wiki.libsdl.org/SDL3/SDL_GetGPUDeviceProperties
- https://wiki.libsdl.org/SDL3/SDL_GPUTextureSupportsFormat
- https://wiki.libsdl.org/SDL3/SDL_ClaimWindowForGPUDevice
- https://wiki.libsdl.org/SDL3/SDL_SetGPUSwapchainParameters
- https://wiki.libsdl.org/SDL3/SDL_SetGPUAllowedFramesInFlight
