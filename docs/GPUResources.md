# GPU resources and transfers

Import `SDL3.GPU.Resources` or the umbrella module `SDL3`. All managed
operations follow the main-thread and scoped resource conventions of
[GPU device management](GPU.md).

## Resources

| Function | Resource |
| --- | --- |
| `withGPUBuffer` | `GPUBuffer n`, a device buffer of n bytes |
| `withGPUTransferBuffer` | `GPUTransferBuffer direction n`, CPU-visible staging |
| `withGPUTexture` | `GPUTexture`, immutable allocation configuration |
| `withGPUSampler` | `GPUSamplerHandle`, filtering and addressing |

Allocation requires a live GPU device. Resources are released before
the enclosing device scope exits, including on a returned Left.
Escaped aliases fail through the managed resource slot. Operations
involving two resources reject different devices. The unsafe pointer
bridges are for future pipeline and command integrations, not for
retaining native pointers outside the callback.

Buffer usages are typed selectors for vertex, index, indirect, graphics
storage read and compute storage read/write. Sizes are nonzero and
limited to Uint32, with empty usage lists and vertex/index combinations
rejected. GPU allocations have undefined initial contents. Initialize
all bytes or texels that will be read.

## Buffers

Use the following sequence inside a live device scope, checking each
Either before continuing:

1. Allocate `withGPUBuffer device 16 [GPUVertexBuffer]`.
2. Allocate `withGPUTransferBuffer device GPUUpload 16`.
3. Fill a scoped `ByteBuffer 16` and call
   `writeGPUTransferBuffer upload bytes 0 (MkGPUByteRange 0 16)`.
4. Call `uploadGPUBuffer upload buffer (MkGPUByteRange 0 16) 0`.
5. Allocate `withGPUTransferBuffer device GPUDownload 16`.
6. Call `downloadGPUBuffer buffer download (MkGPUByteRange 0 16) 0`.
7. Copy into CPU bytes with
   `readGPUTransferBuffer download bytes 0 (MkGPUByteRange 0 16)`.

`copyGPUBuffer` copies between two distinct device buffers.
Ranges use Nat and are checked before narrowing. GPU buffer copies
require four-byte aligned offsets and lengths. CPU staging reads/writes
may be byte granular. Direction indexing prevents reading an upload
buffer or writing a download buffer with these managed functions.

Only the last successfully populated interval of a transfer buffer
is tracked, rather than a union of all written intervals. An upload
requires a preceding CPU write covering its full source interval.
A download read requires a preceding completed GPU download covering
its full interval.

## Textures and samplers

`GPUTextureConfig` describes a native format, texture type, usage list,
dimensions, layers/depth, mip levels and samples. Allocation checks
shape (including cube faces), mip counts and sample support.
`getGPUTextureConfig` returns the original configuration.

`GPUImageRegion` identifies a mip, layer and xyz extent.
`fullGPUImageRegion config mip layer` gives a complete subresource.
`gpuImageRegionBytes` checks dimensions and calculates tightly packed
bytes, without overflow before Uint32 conversion.

`uploadGPUTexture` and `downloadGPUTexture` accept checked regions and
a texel-aligned staging offset. Transfers are limited to single-sample
uncompressed color formats. Array/cube transfers address one face or
layer at a time. Volume textures use the z and depth fields.
`copyGPUTexture` copies entire matching subresources of distinct
textures with the same format, type and extent. No format conversion
is performed.

`defaultGPUSamplerConfig` provides linear filtering, linear mipmap
interpolation and clamp-to-edge addressing. Configuration exposes
LOD range and bias, optional anisotropy and optional comparison.
Sampler creation validates finite parameters and anisotropy 1–16.
Hardware support remains the responsibility of the native implementation.

## Synchronization

The transfer API uses synchronous, fence-backed operations.
The shim waits for device idle before mapping staging buffers or
submitting a copy, records one copy pass, submits it, waits for its
fence, and releases the fence. CPU mappings are never exposed and
resource cycling is disabled. This favors predictable ownership and
correctness over throughput. A failed synchronization is returned as
an SDL error, not a successful transfer.

Asynchronous staging, command-buffer batching, resource cycling,
compressed/depth/MSAA transfers, custom row pitch, mip generation and
subregion texture-to-texture copies remain deferred. Shader and pipeline
creation are covered in [GPUPipeline.md](GPUPipeline.md). Rendering and
resource binding are covered in [GPUCommands.md](GPUCommands.md).

## Validation

```sh
pack run sdl3-gpu-example
SDL3_TEST_GPU=1 make -C support test
cd test
SDL3_TEST_GPU=1 pack run
```

The example includes a four-byte buffer round trip. Tests exercise
selectors, invalid sizes and ranges, texture sizing, staging direction
and initialization, resource lifetime, and hardware buffer/texture
round trips. Strict GPU testing fails instead of skipping an unavailable
desktop backend.

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_CreateGPUBuffer
- https://wiki.libsdl.org/SDL3/SDL_CreateGPUTexture
- https://wiki.libsdl.org/SDL3/SDL_CreateGPUSampler
- https://wiki.libsdl.org/SDL3/SDL_MapGPUTransferBuffer
- https://wiki.libsdl.org/SDL3/SDL_GPUTextureTransferInfo
- https://wiki.libsdl.org/SDL3/SDL_SubmitGPUCommandBufferAndAcquireFence
