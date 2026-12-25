# GPU compute pipelines and compute passes

`SDL3.GPU.Compute` is exported by `SDL3` and builds on the GPU device,
resource and command buffer APIs. It targets SDL 3.4 or newer and does
not require shader translation libraries.

## Pipelines

A compute pipeline combines the shader code and compute state into
one owned object. Use `withGPUComputePipeline` with a `ByteBuffer n`,
`withGPUComputePipelineBytes` with a list of bytes, or
`withGPUMSLComputePipeline` with non-NUL ASCII Metal source.

`GPUComputePipelineConfig` includes the shader format, entry point,
`GPUComputeLayout` and local workgroup size (`GPUComputeSize`).
`MkGPUComputeLayout` takes counts in this order:

1. Samplers.
2. Read-only storage textures.
3. Read-only storage buffers.
4. Writable storage textures.
5. Writable storage buffers.
6. Uniform buffers.

Counts are conservatively limited to 16 samplers, eight of each
storage category and four uniform slots. Local workgroups are limited
to 1024 threads total, with individual dimensions no greater than
1024, 1024 and 64. These are library validation limits and not a
guarantee of hardware support. The backend has the final say.
Shader metadata must match the shader's actual declaration.

The shader code is borrowed only during pipeline creation.
`getGPUComputePipelineConfig` returns its immutable declaration.
Released pipeline aliases fail with a structured `SDLError`.

## Recording and dispatch

```mermaid
flowchart TD
    D[GPU device] --> P[Compute pipeline]
    D --> B[Storage buffers and textures]
    D --> C[Command buffer]
    P --> W[Compute pass]
    B --> W
    C --> W
    W --> E[End pass]
    E --> F[Submit and wait]
    F --> R[Read back through transfer buffer]
```

For example, given a live device and pipeline with one writable
buffer, zero read-only resources and no uniforms:

```idris
withGPUBuffer device 4 [GPUComputeBufferWrite] $ \buffer =>
  withGPUCommandBuffer device $ \cmd =>
    withGPUComputePass cmd [] [MkGPUComputeBufferBinding buffer False] $ \pass => do
      result <- bindGPUComputePipeline pass pipeline
      case result of
        Left err => pure (Left err)
        Right () => dispatchGPUCompute pass (MkGPUComputeSize 1 1 1)
```

`withGPUComputePass` accepts writable texture and buffer bindings in
slot order. The writable texture binding carries mip, layer and cycle.
The writable buffer binding hides the capacity index so that buffers
of different sizes can be placed in the same pass. Cycling is explicit,
and callers must not rely on old contents after cycling.

Writable textures must be single-sample 2D or 2D-array textures
allocated with `GPUComputeStorageWrite` or
`GPUComputeStorageReadWrite`. Writable buffers must have
`GPUComputeBufferWrite`. The managed layer conservatively rejects
duplicate writable textures even if the subresources differ.

The pipeline's writable counts must match the pass's binding lists.
Bind additional resources after binding the pipeline:

| Operation | Resource requirement |
| --- | --- |
| `bindGPUComputeSampler` | `GPUSampler` plus live sampler handle |
| `bindGPUComputeStorageTexture` | `GPUComputeStorageRead` |
| `bindGPUComputeStorageBuffer` | `GPUComputeBufferRead` |
| `pushGPUComputeUniformData` | Aligned byte range, up to 16 KiB |
| `dispatchGPUCompute` | Positive Uint32 group counts |
| `dispatchGPUComputeIndirect` | `GPUIndirectBuffer`, 12-byte range aligned to four bytes |

Indirect commands contain three native Uint32 group counts (X, Y, Z).
Their contents are not read or validated by the managed layer.
All shader slots must be populated before dispatch. Rebinding a
pipeline requires reinitializing the managed read-only and uniform
slots. The library checks ownership, usage, slot bounds, native
range representability and resource liveness. It rejects read-only
aliases of writable targets, including indirect dispatch buffers.

Shader-side indexing, resource sizes required by the shader,
uniform layout (including SDL's std140 alignment requirements),
storage-buffer layout (std430),
actual dispatch limits and shader format compatibility remain
the caller's responsibility.

## Synchronization and ownership

Render and compute passes share a single active-pass guard.
One command buffer can contain successive compute or render passes,
but they cannot be nested. Passes are ended and aliases invalidated
on a returned success or failure. A returned failure cancels an
offscreen command buffer, while a frame with an acquired drawable
must still be submitted according to SDL's swapchain contract.

Dispatches within the same compute pass are not implicitly ordered
for resource hazards. If one dispatch consumes another's output,
end the first pass and begin another pass before accessing the
result. Do not dispatch overlapping writes within a pass when
their order matters. Simultaneous texture reads and writes require
the simultaneous-read-write usage and native format support.

The existing synchronous command-buffer scope waits for completion
before returning. Use the [GPU resource download APIs](GPUResources.md) outside recording
to inspect results. Keep GPU work on the owning thread. As elsewhere
in the library, callback cleanup covers returned `Either` results,
not arbitrary runtime exceptions.

## Example and validation

Run the standalone Metal compute example:

```sh
pack run sdl3-compute-example
```

Expected first-byte output: `42`. Other backends require compatible
caller-provided shader binaries. No display window is created.

```sh
make verify
SDL3_TEST_GPU=1 make -C support test
cd test
pack cleanbuild
SDL3_TEST_GPU=1 pack run
```

The Metal fixtures exercise direct and indirect dispatch and
buffer readback. Managed tests also exercise uniform and read-only
buffer slots, cancellation, nested passes, escaped handles and an
optional storage-texture write/readback when supported.
Hardware-independent validators run even without a usable GPU.
Strict GPU mode requires a usable desktop backend, but the Metal
fixtures explicitly skip when MSL is unavailable.

## Limitations

Shader reflection and compilation/translation, backend-specific
compute capabilities beyond existing format queries, detached
asynchronous execution, writable volume/cube subresources, general
copy-pass batching, and automatic GPU hazard analysis remain deferred.

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_GPUComputePipelineCreateInfo
- https://wiki.libsdl.org/SDL3/SDL_CreateGPUComputePipeline
- https://wiki.libsdl.org/SDL3/SDL_BeginGPUComputePass
- https://wiki.libsdl.org/SDL3/SDL_GPUStorageTextureReadWriteBinding
- https://wiki.libsdl.org/SDL3/SDL_BindGPUComputeStorageBuffers
- https://wiki.libsdl.org/SDL3/SDL_PushGPUComputeUniformData
- https://wiki.libsdl.org/SDL3/SDL_DispatchGPUCompute
- https://wiki.libsdl.org/SDL3/SDL_DispatchGPUComputeIndirect
