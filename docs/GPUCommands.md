# GPU command buffers, render passes and presentation

Import `SDL3.GPU.Commands` or the umbrella module `SDL3`.
Command recording uses [device and window claim scopes](GPU.md),
[GPU resource scopes](GPUResources.md) and
[graphics pipeline scopes](GPUPipeline.md).

## Command recording and fences

`withGPUCommandBuffer device action` acquires a command buffer, records
within the callback, and submits and waits on success. Returning a Left
cancels an offscreen command buffer. A managed command handle is closed
before native submission or cancellation.

`withGPUCommandBufferFence device record afterSubmit` provides a
separate callback after submission with the recording result and a
scoped `GPUFence`. It can call `queryGPUFence` and `waitGPUFence`.
Even if that callback returns a Left, the scope waits before releasing
the fence. A closure that returns a native error receives the original
error and, when necessary, supplemental cleanup failure information.

A device rejects nested managed command scopes. A command rejects
nested managed passes. Multiple sequential render passes are supported.
These operations and their resource slots are main-thread-confined. Returned Either failures are bracketed, not
arbitrary runtime exceptions or process termination.

The managed API intentionally waits before returning to the enclosing
resource scopes. It does not expose detached asynchronous submissions,
manual consumption of raw command pointers or arbitrary interop.
Prepare and upload buffer and texture contents before recording.
[Synchronous transfers](GPUResources.md) are available outside recording.
Do not mutate or release resources being recorded, and keep them in
enclosing scopes through submission.

## Presenting frames

A frame borrows one swapchain image from an existing GPU window claim:

```idris
withGPUFrame device claim GPUTryFrame $ \command, image =>
  withGPUSwapchainPass command image GPUClear
    (MkGPUClearColor 0.04 0.06 0.1 1) Nothing $ \pass =>
      pure (Right ())
```

`GPUWaitForFrame` uses SDL's blocking acquisition and `GPUTryFrame`
uses its nonblocking acquisition. Both return `Right Nothing` when
SDL succeeds but supplies no drawable (for example a minimized
window). The empty command is then cancelled. The callback only runs
for a non-null drawable. `getGPUSwapchainImageInfo` reports the
actual pixel extent and native format.

The acquired image is borrowed, write-only and restricted to its
acquiring command. It is neither released by user code nor exposed
as an owned `GPUTexture`. SDL presents the image automatically on
submission. SDL prohibits cancellation after successful drawable
acquisition, so a returned recording error still ends passes and
submits the recorded frame before returning the original failure.
Consequently a failed frame callback is not a rollback.

The enclosing frame scope rejects swapchain reconfiguration, nested
frames, same-device nested commands and waiting for the same swapchain
until the frame is finished. Use the swapchain format to construct a
matching pipeline before recording.

## Render targets

`withGPURenderPass` takes up to four owned color attachments and an
optional depth/stencil attachment. At least one attachment is required.
Each is a base-level 2D texture with the corresponding target usage,
and all must belong to the command's device, have equal extents and
sample counts, and refer to distinct resources.

`GPUColorAttachment` declares a texture, float clear color, load
operation and store operation. Load operations are `GPULoad`,
`GPUClear` and `GPUDontCare`. Color store actions include
`GPUStoreColor`, `GPUDiscardColor`, `GPUResolveColor target` and
`GPUResolveAndStoreColor target`. A resolve requires a matching
single-sample color texture and a multisample source. Resolve
destinations also count as active attachments for hazard checks.

`GPUDepthAttachment` declares independent depth and stencil
load/store operations and their clear values. A depth-only texture
requires discard stencil operations. `withGPUSwapchainPass` always
stores the single-sample borrowed color target for presentation and
can take an optional matching depth attachment.

Load operations require previously defined contents. Managed code
does not track which GPU pixels have been initialized. SDL establishes
a default viewport and scissor when beginning a pass. Native render
target arrays are temporary C descriptors freed immediately after
beginning the pass. The managed pass is invalidated before its
native end call.

## Recording draws

```idris
withGPUFrame device claim GPUTryFrame $ \command, image =>
  withGPUSwapchainPass command image GPUClear
    (MkGPUClearColor 0.04 0.06 0.1 1) Nothing $ \pass => do
      bound <- bindGPUGraphicsPipeline pass pipeline
      case bound of
        Left err => pure (Left err)
        Right () => drawGPUPrimitives pass 3 1 0 0
```

This example assumes a pipeline whose vertex shader uses vertex ID
and whose resource layout is empty. The draw counts are vertices,
instances, first vertex and first instance.

A pipeline must be live, device-compatible and match the render
pass's ordered color formats, optional depth format and sample count.
Every binding and draw requires a live pass, and a draw requires
a bound pipeline. Binding a different pipeline resets managed
binding tracking, so rebind its resources.

| Function | Purpose |
| --- | --- |
| `bindGPUVertexBuffer` | Vertex binding at a declared slot and byte offset |
| `bindGPUIndexBuffer` | Uint16 or Uint32 indices at an aligned offset |
| `bindGPUTextureSampler` | Vertex/fragment sampled texture and sampler |
| `bindGPUGraphicsStorageTexture` | Read-only storage texture |
| `bindGPUGraphicsStorageBuffer` | Read-only storage buffer |
| `pushGPUUniformData` | Copies scoped bytes to a shader uniform slot |
| `setGPUViewport` | Viewport and depth interval |
| `setGPUScissor` | Nonnegative rectangle within target extent |
| `setGPUBlendConstants` | Four blend constants in the unit interval |
| `setGPUStencilReference` | Dynamic stencil reference |
| `drawGPUPrimitives` | Nonindexed and instanced draws |
| `drawGPUIndexedPrimitives` | Indexed and instanced draws |

The shader layout counts must match the actual shader. All declared
resource slots must be bound before drawing. Vertex and index buffers
must have the appropriate usage. Sampled and storage textures cannot
be active render or resolve attachments. Bound resource handles are
checked again before drawing. Shader texture dimensionality and
storage buffer layout remain the caller's responsibility.

Nonindexed draws validate the entire final vertex and instance
stride using arbitrary-precision arithmetic. Indexed draws check
index-buffer capacity and instance ranges, but cannot inspect
GPU-resident index values. The caller must ensure the indices plus
the signed base vertex address valid vertices. The portable convention
for vertex-ID and instance-ID shaders is to use zero first-vertex and
first-instance arguments.

Uniform data must be packed according to SDL's alignment rules
(std140), with a maximum managed payload of 16 KiB and four-byte
aligned range. Push data while the pass is recording, after the
pipeline is bound.

## Validation and example

```sh
pack run sdl3-gpu-example
SDL3_TEST_GPU=1 make -C support test
cd test
SDL3_TEST_GPU=1 pack run
```

The example creates a visible window, polls events and presents a
triangle on Metal for up to 180 iterations. It reports the number
of frames presented and exits on a close request. Other backends
require compatible shader binaries and skip the MSL fixture.

The integration suite includes shader-independent offscreen clear
and readback, cancellation, nested scope rejection, escaped handles,
fence completion, optional multisample resolve and depth-only clears.
The Metal fixture tests resource binding and indexed rendering with
pixel readback. Native tests include a vertex buffer draw, color
clear/cancellation and optional swapchain acquisition. Even visible windows
may legitimately return no drawable, so the visible example provides
an explicit presentation check.

## Limitations

Detached asynchronous submissions, command-buffer copy batching,
resource cycling, indirect draws, non-base-level/array/3D render
targets, mixed attachment extents, multiple-window acquisition
within one command and shader reflection are not supported by the managed command API. Compute passes are covered in [GPUCompute.md](GPUCompute.md)
and share the render pass guard.

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_AcquireGPUCommandBuffer
- https://wiki.libsdl.org/SDL3/SDL_CancelGPUCommandBuffer
- https://wiki.libsdl.org/SDL3/SDL_WaitAndAcquireGPUSwapchainTexture
- https://wiki.libsdl.org/SDL3/SDL_AcquireGPUSwapchainTexture
- https://wiki.libsdl.org/SDL3/SDL_BeginGPURenderPass
- https://wiki.libsdl.org/SDL3/SDL_GPUColorTargetInfo
- https://wiki.libsdl.org/SDL3/SDL_GPUDepthStencilTargetInfo
- https://wiki.libsdl.org/SDL3/SDL_DrawGPUPrimitives
- https://wiki.libsdl.org/SDL3/SDL_DrawGPUIndexedPrimitives
- https://wiki.libsdl.org/SDL3/SDL_SubmitGPUCommandBufferAndAcquireFence
