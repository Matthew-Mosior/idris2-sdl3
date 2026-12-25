# GPU shaders and graphics pipelines

Import `SDL3.GPU.Pipeline` or the umbrella module `SDL3`.
The GPU device and resource scopes described in [GPU.md](GPU.md) and
[GPUResources.md](GPUResources.md) also apply here.

## Shaders

`GPUShader GPUVertexStage` and `GPUShader GPUFragmentStage` are distinct
types. A graphics pipeline accepts one of each in that order.
A `GPUShaderConfig` specifies the code format, UTF-8 entry point name
and a `GPUShaderLayout` declaring the numbers of samplers, storage
textures, storage buffers and uniform buffers for that stage.

- `withGPUShader` accepts a scoped `ByteBuffer n`.
- `withGPUShaderBytes` stages a list of bytes in temporary native memory.
- `withGPUMSLShader` accepts ASCII Metal Shading Language source.
- `getGPUShaderConfig` returns the immutable declared metadata.

The shader functions accept SPIR-V, DXBC, DXIL, MSL and metallib.
Advertise only shader formats the application can supply in the device
configuration. Shader creation checks the device's actual supported formats.
SPIR-V code must have a nonzero size divisible by four. Private formats
are excluded. The portable managed limits are 16 samplers, 8 storage
textures, 8 storage buffers and 4 uniform buffers per stage.
Code compilation, reflection, resource binding and shader translation
are not implemented here. The declaration must match the code and follow
[SDL's shader binding conventions](https://wiki.libsdl.org/SDL3/SDL_CreateGPUShader).
For large binary assets prefer the native byte-buffer API.

## Pipeline configuration

`GPUGraphicsPipelineConfig` includes:

| Field | Description |
| --- | --- |
| vertices | Buffer slots, byte pitch, input rate, attribute locations, formats and offsets |
| topology | Triangle/line lists or strips, point lists |
| rasterizer | Fill, cull, winding, optional depth bias, depth clipping |
| samples | Sample count and optional alpha-to-coverage |
| colors | Ordered color target formats, independent blend and write mask |
| depthStencil | Optional depth/stencil attachment, depth comparison/write, stencil masks and face operations |

Use `defaultGPUGraphicsPipelineConfig format` for an opaque single-sample
color target with triangle-list topology, no vertex inputs, no depth
testing, no bias and no culling. The format can come directly from
`getGPUSwapchainTextureFormat` or `gpuTextureFormat`.

`GPUVertexLayout` accepts up to 16 buffer slots and 16 unique attribute
locations. Buffer pitch must be positive and all attributes must
reference a declared buffer, with their byte extent fitting within
pitch. The supported vertex formats include scalar and vector 32-bit
integers and floats, packed 8/16-bit integers and normalized variants,
and 16-bit float vectors. Instance input rate is supported, with
SDL's reserved instance step rate set to zero.

Color attachment state supports up to four targets, with separate RGB
and alpha blend factors and operations. A missing write mask enables
all channels, while `Just []` disables every channel. `alphaGPUBlend`
provides conventional non-premultiplied alpha blending.

Depth/stencil state can be used with or without color targets.
A depth-only format cannot enable stencil. Sample counts and attachment
usage support are queried from the device before pipeline creation.
Alpha-to-coverage requires multisampling and a color target.
Device/backend-specific requirements, shader input/output matching and
blend support are still subject to SDL and the graphics driver.

## Example

On Metal, a simple pipeline can be created without precompiled binaries.
This example assumes a live `GPUDevice` and a suitable color target format.

```idris
let vertex = "#include <metal_stdlib>\nusing namespace metal;\nvertex float4 vs(uint id [[vertex_id]]) { return float4(0, 0, 0, 1); }"
let fragment = "#include <metal_stdlib>\nusing namespace metal;\nfragment float4 fs() { return float4(1, 0, 0, 1); }"
withGPUMSLShader device GPUVertexStage "vs" emptyGPUShaderLayout vertex $ \v =>
  withGPUMSLShader device GPUFragmentStage "fs" emptyGPUShaderLayout fragment $ \f =>
    withGPUGraphicsPipeline device v f
      (defaultGPUGraphicsPipelineConfig format) $ \pipeline =>
        pure (Right ())
```

Pipeline creation does not issue a draw or submit commands.
Use backend-compatible compiled bytes for Vulkan or Direct3D.

## Ownership and validation

Both shader stages must be live and owned by the same device used for
pipeline creation. The shader and pipeline resources use the existing
main-thread-confined resource slots and return structured errors on
closed aliases. A temporary, zero-initialized C descriptor owns the
native vertex/buffer/target arrays, and is released before the pipeline
callback. Shader pointers are borrowed only during pipeline creation.
The managed pipeline scope is nested inside both shader scopes.
Native pipeline state is immutable and available through
`getGPUGraphicsPipelineConfig`. Unsafe native pointer bridges are
available for explicit foreign interoperability. Managed command recording
is described in [GPUCommands.md](GPUCommands.md).

The shader and pipeline integration tests exercise metadata and layout
validation without a GPU. The native and managed hardware paths use MSL
fixtures on Metal and explicitly report a skip on backends without MSL.
The Metal fixture requires no additional shader compiler.
The example creates a pipeline against its claimed swapchain format.

```sh
pack run sdl3-gpu-example
SDL3_TEST_GPU=1 make -C support test
cd test
SDL3_TEST_GPU=1 pack run
```

The strict GPU variable requires a desktop GPU, not an MSL-capable
backend. Shaders for other backends must be supplied in their supported
formats. Rendering, resource binding, command buffers and render passes
are covered in [GPUCommands.md](GPUCommands.md). Compute pipelines
are covered in [GPUCompute.md](GPUCompute.md).

## SDL references

- https://wiki.libsdl.org/SDL3/SDL_GPUShaderCreateInfo
- https://wiki.libsdl.org/SDL3/SDL_CreateGPUShader
- https://wiki.libsdl.org/SDL3/SDL_GPUGraphicsPipelineCreateInfo
- https://wiki.libsdl.org/SDL3/SDL_GPUVertexInputState
- https://wiki.libsdl.org/SDL3/SDL_GPUColorTargetBlendState
- https://wiki.libsdl.org/SDL3/SDL_GPUDepthStencilState
- https://wiki.libsdl.org/SDL3/SDL_CreateGPUGraphicsPipeline
