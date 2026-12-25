/* Native ownership adapters for Phase 7E. The Idris layer validates logical
 * ranges and confines owned handles to main-thread scopes. */

typedef struct IdrisCameraFormats {
    SDL_CameraSpec **items;
    uint32_t count;
} IdrisCameraFormats;

static IdrisCameraFormats *remaining_camera_formats(SDL_CameraID id, uint32_t maximum)
{
    if (maximum > 4096) {
        SDL_SetError("Camera format limit exceeds 4096");
        return NULL;
    }
    int count = 0;
    SDL_CameraSpec **items = SDL_GetCameraSupportedFormats(id, &count);
    if (!items) return NULL;
    if (count < 0 || (uint32_t)count > maximum) {
        SDL_free(items);
        SDL_SetError("Camera formats exceed the caller limit");
        return NULL;
    }
    for (int i = 0; i < count; ++i) {
        if (!items[i]) {
            SDL_free(items);
            SDL_SetError("Invalid camera format list");
            return NULL;
        }
    }
    IdrisCameraFormats *result = SDL_malloc(sizeof(*result));
    if (!result) { SDL_free(items); return NULL; }
    result->items = items;
    result->count = (uint32_t)count;
    return result;
}

static void remaining_camera_formats_free(IdrisCameraFormats *formats)
{
    SDL_free(formats->items);
    SDL_free(formats);
}

static int64_t *remaining_camera_spec(const SDL_CameraSpec *spec)
{
    int64_t *result = SDL_malloc(6 * sizeof(*result));
    if (!result) return NULL;
    result[0] = spec->format;
    result[1] = spec->colorspace;
    result[2] = spec->width;
    result[3] = spec->height;
    result[4] = spec->framerate_numerator;
    result[5] = spec->framerate_denominator;
    return result;
}

typedef struct IdrisCameraCopy {
    SDL_Surface *surface;
    uint64_t timestamp;
} IdrisCameraCopy;

/* A native camera surface is returned immediately, including on copy failure.
 * A non-null empty result means that the nonblocking poll found no frame. */
static IdrisCameraCopy *remaining_camera_copy(SDL_Camera *camera)
{
    IdrisCameraCopy *result = SDL_calloc(1, sizeof(*result));
    if (!result) return NULL;
    SDL_ClearError();
    SDL_Surface *frame = SDL_AcquireCameraFrame(camera, &result->timestamp);
    if (!frame) {
        if (*SDL_GetError()) { SDL_free(result); return NULL; }
        return result;
    }
    result->surface = SDL_DuplicateSurface(frame);
    if (!result->surface) {
        /* Release may change the SDL diagnostic. */
        char message[512];
        SDL_strlcpy(message, SDL_GetError(), sizeof(message));
        SDL_ReleaseCameraFrame(camera, frame);
        SDL_free(result);
        SDL_SetError("%s", message);
        return NULL;
    }
    SDL_ReleaseCameraFrame(camera, frame);
    return result;
}

static void remaining_camera_copy_free(IdrisCameraCopy *copy)
{
    if (copy->surface) SDL_DestroySurface(copy->surface);
    SDL_free(copy);
}

static SDL_Surface *remaining_camera_copy_take(IdrisCameraCopy *copy)
{
    SDL_Surface *surface = copy->surface;
    copy->surface = NULL;
    return surface;
}

typedef struct IdrisEnvironmentList {
    char **items;
    uint32_t count;
} IdrisEnvironmentList;

static IdrisEnvironmentList *remaining_environment_list(SDL_Environment *env, uint32_t max)
{
    if (max > 4096) { SDL_SetError("Environment limit exceeds 4096"); return NULL; }
    char **items = SDL_GetEnvironmentVariables(env);
    if (!items) return NULL;
    uint32_t count = 0;
    while (count < max && items[count]) ++count;
    if (items[count]) {
        SDL_free(items);
        SDL_SetError("Environment exceeds the caller limit");
        return NULL;
    }
    IdrisEnvironmentList *result = SDL_malloc(sizeof(*result));
    if (!result) { SDL_free(items); return NULL; }
    result->items = items;
    result->count = count;
    return result;
}

static void remaining_environment_list_free(IdrisEnvironmentList *list)
{
    SDL_free(list->items);
    SDL_free(list);
}

typedef struct IdrisArgv {
    char **items;
    uint32_t count;
    size_t bytes;
} IdrisArgv;

static IdrisArgv *remaining_argv(uint32_t count)
{
    if (!count || count > 256) { SDL_SetError("Expected 1 to 256 arguments"); return NULL; }
    IdrisArgv *args = SDL_calloc(1, sizeof(*args));
    if (!args) return NULL;
    args->items = SDL_calloc((size_t)count + 1, sizeof(*args->items));
    if (!args->items) { SDL_free(args); return NULL; }
    args->count = count;
    return args;
}

static void remaining_argv_free(IdrisArgv *args)
{
    for (uint32_t i = 0; i < args->count; ++i) SDL_free(args->items[i]);
    SDL_free(args->items);
    SDL_free(args);
}

static bool remaining_argv_set(IdrisArgv *args, uint32_t i, const char *value)
{
    if (i >= args->count || args->items[i] || !value)
        return SDL_SetError("Invalid or duplicate argument");
    size_t bytes = SDL_strlen(value);
    if (bytes >= 1048576 || bytes + 1 > 1048576 - args->bytes)
        return SDL_SetError("Argument vector exceeds one MiB");
    args->items[i] = SDL_strdup(value);
    if (!args->items[i]) return false;
    args->bytes += bytes + 1;
    return true;
}

static SDL_Process *remaining_process_start(IdrisArgv *args, SDL_Environment *env)
{
    for (uint32_t i = 0; i < args->count; ++i)
        if (!args->items[i]) { SDL_SetError("Incomplete argument vector"); return NULL; }
    if (!*args->items[0]) { SDL_SetError("Empty program name"); return NULL; }
    if (!env) return SDL_CreateProcess((const char * const *)args->items, false);
    SDL_PropertiesID props = SDL_CreateProperties();
    if (!props) return NULL;
    SDL_Process *process = NULL;
    if (SDL_SetPointerProperty(props, SDL_PROP_PROCESS_CREATE_ARGS_POINTER, args->items) &&
        SDL_SetPointerProperty(props, SDL_PROP_PROCESS_CREATE_ENVIRONMENT_POINTER, env))
        process = SDL_CreateProcessWithProperties(props);
    if (!process) {
        char message[512];
        SDL_strlcpy(message, SDL_GetError(), sizeof(message));
        SDL_DestroyProperties(props);
        SDL_SetError("%s", message);
    } else SDL_DestroyProperties(props);
    return process;
}

/* Separate the running state from all possible signed process exit codes. */
static int64_t *remaining_process_status(SDL_Process *process, bool block)
{
    int64_t *result = SDL_malloc(2 * sizeof(*result));
    if (!result) return NULL;
    int code = 0;
    SDL_ClearError();
    bool exited = SDL_WaitProcess(process, block, &code);
    if (!exited && (block || *SDL_GetError())) { SDL_free(result); return NULL; }
    result[0] = exited;
    result[1] = code;
    return result;
}

/* Function pointers are never cast to data pointers. This slot is available
 * for explicitly typed native C consumers through the unsafe handle API. */
typedef struct IdrisFunctionSlot {
    SDL_FunctionPointer function;
} IdrisFunctionSlot;

static IdrisFunctionSlot *remaining_symbol(SDL_SharedObject *object, const char *name)
{
    SDL_FunctionPointer function = SDL_LoadFunction(object, name);
    if (!function) return NULL;
    IdrisFunctionSlot *slot = SDL_malloc(sizeof(*slot));
    if (slot) slot->function = function;
    return slot;
}

/* Clipboard MIME results are SDL-owned until this adapter releases them. */
typedef struct IdrisClipboardTypes {
    char **items;
    uint32_t count;
} IdrisClipboardTypes;

static IdrisClipboardTypes *remaining_clipboard_types(uint32_t maximum)
{
    if (maximum > 4096) { SDL_SetError("MIME type limit exceeds 4096"); return NULL; }
    size_t count = 0;
    char **items = SDL_GetClipboardMimeTypes(&count);
    if (!items) return NULL;
    if (count > maximum) { SDL_free(items); SDL_SetError("MIME types exceed caller limit"); return NULL; }
    IdrisClipboardTypes *list = SDL_malloc(sizeof(*list));
    if (!list) { SDL_free(items); return NULL; }
    list->items = items;
    list->count = (uint32_t)count;
    return list;
}

static void remaining_clipboard_types_free(IdrisClipboardTypes *list)
{
    SDL_free(list->items);
    SDL_free(list);
}

typedef struct IdrisClipboardData {
    void *data;
    size_t size;
} IdrisClipboardData;

static IdrisClipboardData *remaining_clipboard_data(const char *mime, uint64_t maximum)
{
    if (maximum > SIZE_MAX) { SDL_SetError("Invalid clipboard limit"); return NULL; }
    size_t size = 0;
    void *data = SDL_GetClipboardData(mime, &size);
    if (!data) return NULL;
    if (size > (size_t)maximum) { SDL_free(data); SDL_SetError("Clipboard data exceeds limit"); return NULL; }
    IdrisClipboardData *result = SDL_malloc(sizeof(*result));
    if (!result) { SDL_free(data); return NULL; }
    result->data = data;
    result->size = size;
    return result;
}

static void remaining_clipboard_data_free(IdrisClipboardData *data)
{
    SDL_free(data->data);
    SDL_free(data);
}

static bool remaining_clipboard_copy(IdrisClipboardData *data, void *dest,
                                     uint64_t capacity, uint64_t offset)
{
    if (capacity > SIZE_MAX || offset > capacity || data->size > capacity - offset)
        return SDL_SetError("Clipboard destination is too small");
    if (data->size) SDL_memcpy((uint8_t *)dest + (size_t)offset, data->data, data->size);
    return true;
}
