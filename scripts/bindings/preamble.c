#include "sdl3-idris.h"
#include <limits.h>
#include <float.h>
#define SDL_MAIN_HANDLED
#include <SDL3/SDL_main.h>

_Static_assert(CHAR_BIT == 8, "8-bit bytes required");
_Static_assert(sizeof(SDL_InitFlags) == 4, "Unexpected SDL_InitFlags ABI");
_Static_assert(sizeof(SDL_PropertiesID) == 4, "Unexpected SDL_PropertiesID ABI");
_Static_assert(sizeof(size_t) <= sizeof(uint64_t), "Unsupported size_t");
_Static_assert(sizeof(int) == 4, "32-bit SDL int required");
_Static_assert(sizeof(SDL_WindowFlags) == 8, "Unexpected SDL_WindowFlags ABI");
_Static_assert(sizeof(SDL_DisplayID) == 4, "Unexpected SDL_DisplayID ABI");
_Static_assert(sizeof(SDL_WindowID) == 4, "Unexpected SDL_WindowID ABI");

typedef struct IdrisWAV {
    SDL_AudioSpec spec;
    Uint8 *data;
    Uint32 length;
} IdrisWAV;

typedef struct IdrisGPUPipelineInfo {
    SDL_GPUGraphicsPipelineCreateInfo info;
    SDL_GPUVertexBufferDescription buffers[16];
    SDL_GPUVertexAttribute attributes[16];
    SDL_GPUColorTargetDescription colors[4];
} IdrisGPUPipelineInfo;

typedef struct IdrisGPUFrame {
    SDL_GPUTexture *texture;
    Uint32 width, height;
} IdrisGPUFrame;

typedef struct IdrisGPURenderInfo {
    SDL_GPUColorTargetInfo colors[4];
    Uint32 count;
    SDL_GPUDepthStencilTargetInfo depth;
    bool has_depth;
} IdrisGPURenderInfo;

typedef struct IdrisGPUComputeInfo {
    SDL_GPUStorageTextureReadWriteBinding textures[8];
    SDL_GPUStorageBufferReadWriteBinding buffers[8];
    Uint32 texture_count, buffer_count;
} IdrisGPUComputeInfo;

typedef struct IdrisDirectoryEntry {
    const char *directory;
    const char *name;
} IdrisDirectoryEntry;

typedef struct IdrisGlobResult {
    char **items;
    uint32_t count;
} IdrisGlobResult;

#define IDRIS_GPU_CLAIM_PROPERTY "idris.sdl3.gpu.claim"

static uint64_t active_scopes;

static char *copy_string(const char *value)
{
    if (!value) return NULL;
    char *result = SDL_strdup(value);
    if (!result) SDL_SetError("Unable to copy SDL string");
    return result;
}

static char *copy_filesystem_string(const char *value)
{
    if (!value) return NULL;
    char *copy = SDL_strdup(value);
    if (!copy) SDL_SetError("Unable to copy filesystem string");
    return copy;
}

static int valid_float(double value)
{
    return value >= -FLT_MAX && value <= FLT_MAX;
}

static SDL_GPUCopyPass *gpu_begin_copy(SDL_GPUDevice *device, SDL_GPUCommandBuffer **cmd)
{
    /* Do not reuse resources after an earlier failed synchronization. */
    if (!SDL_WaitForGPUIdle(device)) return NULL;
    *cmd = SDL_AcquireGPUCommandBuffer(device);
    if (!*cmd) return NULL;
    SDL_GPUCopyPass *pass = SDL_BeginGPUCopyPass(*cmd);
    if (!pass) {
        SDL_CancelGPUCommandBuffer(*cmd);
        SDL_SetError("Unable to begin GPU copy pass");
    }
    return pass;
}

static bool gpu_finish_copy(SDL_GPUDevice *device, SDL_GPUCommandBuffer *cmd, SDL_GPUCopyPass *pass)
{
    SDL_EndGPUCopyPass(pass);
    SDL_GPUFence *fence = SDL_SubmitGPUCommandBufferAndAcquireFence(cmd);
    if (!fence) return false;
    bool result = SDL_WaitForGPUFences(device, true, &fence, 1);
    SDL_ReleaseGPUFence(device, fence);
    return result;
}

static int valid_rect(double x, double y, double w, double h)
{
    return valid_float(x) && valid_float(y) && valid_float(w) &&
           valid_float(h) && w >= 0 && h >= 0;
}

static void *copy_doubles2(double x, double y)
{
    double *values = SDL_malloc(2 * sizeof(*values));
    if (values) {
        values[0] = x;
        values[1] = y;
    }
    return values;
}

static void *copy_ints4(int64_t a, int64_t b, int64_t c, int64_t d)
{
    int64_t *values = SDL_malloc(4 * sizeof(*values));
    if (values) {
        values[0] = a;
        values[1] = b;
        values[2] = c;
        values[3] = d;
    }
    return values;
}

typedef struct {
    uint32_t status, type, tag, family;
    uint64_t timestamp, u[8];
    double f[6];
    char *text[2];
    char **list;
    int count;
} IdrisEventSnapshot;

static void free_event_snapshot(IdrisEventSnapshot *s)
{
    if (!s) return;
    SDL_free(s->text[0]);
    SDL_free(s->text[1]);
    for (int i = 0; i < s->count; ++i) SDL_free(s->list[i]);
    SDL_free(s->list);
    SDL_free(s);
}

static bool event_copy_text(IdrisEventSnapshot *s, int index, const char *text)
{
    if (!text) return true;
    s->text[index] = SDL_strdup(text);
    return s->text[index] != NULL;
}

static bool event_copy_list(IdrisEventSnapshot *s, const char * const *list, int count)
{
    if (count < 0 || (count && !list) ||
        (size_t)count > SIZE_MAX / sizeof(*s->list))
        return SDL_SetError("Invalid event string list");
    if (!count) return true;
    s->list = SDL_calloc((size_t)count, sizeof(*s->list));
    if (!s->list) return false;
    s->count = count;
    for (int i = 0; i < count; ++i) {
        if (!list[i]) return SDL_SetError("Null event list entry");
        s->list[i] = SDL_strdup(list[i]);
        if (!s->list[i]) return false;
    }
    return true;
}

static bool SDLCALL virtual_sensors_enabled(void *userdata, bool enabled)
{
    (void)userdata; (void)enabled;
    return true;
}
