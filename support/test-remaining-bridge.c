/* Standalone mock for process argument ownership, camera frame release,
 * environment snapshots and shared symbol slots. No hardware is accessed. */
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>

static int live, fail_after = -1;
static char diagnostic[512];
static bool fail_alloc(void)
{
    if (fail_after == 0) {
        strcpy(diagnostic, "mock allocation failure");
        return true;
    }
    if (fail_after > 0) --fail_after;
    return false;
}
static void *SDL_malloc(size_t size)
{
    if (fail_alloc()) return NULL;
    void *ptr = malloc(size);
    if (ptr) ++live;
    return ptr;
}
static void *SDL_calloc(size_t n, size_t size)
{
    if (fail_alloc()) return NULL;
    void *ptr = calloc(n, size);
    if (ptr) ++live;
    return ptr;
}
static void SDL_free(void *ptr)
{
    if (ptr) { --live; free(ptr); }
}
static bool SDL_SetError(const char *fmt, ...)
{
    va_list args;
    va_start(args, fmt);
    vsnprintf(diagnostic, sizeof(diagnostic), fmt, args);
    va_end(args);
    return false;
}
static void SDL_ClearError(void) { *diagnostic = 0; }
static const char *SDL_GetError(void) { return diagnostic; }
static size_t SDL_strlen(const char *s) { return strlen(s); }
static size_t SDL_strlcpy(char *dst, const char *src, size_t n)
{
    size_t len = strlen(src);
    if (n) { size_t take = len < n ? len : n - 1; memcpy(dst, src, take); dst[take] = 0; }
    return len;
}
static char *SDL_strdup(const char *value)
{
    char *copy = SDL_malloc(strlen(value) + 1);
    if (copy) strcpy(copy, value);
    return copy;
}

typedef uint32_t SDL_CameraID;
typedef struct { uint32_t format, colorspace; int width, height, framerate_numerator, framerate_denominator; } SDL_CameraSpec;
typedef struct { int token; } SDL_Surface;
typedef struct { int mode; } SDL_Camera;
static SDL_CameraSpec spec = { 10, 20, 640, 480, 30000, 1001 };
static SDL_Surface native_frame = { 42 };
static int borrowed, releases, destroyed;
static SDL_CameraSpec **SDL_GetCameraSupportedFormats(SDL_CameraID id, int *count)
{
    SDL_CameraSpec **items = SDL_malloc(2 * sizeof(*items));
    if (!items) return NULL;
    *count = 1;
    items[0] = id == 99 ? NULL : &spec;
    items[1] = NULL;
    return items;
}
static SDL_Surface *SDL_AcquireCameraFrame(SDL_Camera *cam, uint64_t *timestamp)
{
    if (cam->mode == 0) return NULL;
    if (cam->mode == -1) { SDL_SetError("camera read failed"); return NULL; }
    assert(!borrowed);
    borrowed = 1;
    *timestamp = 123456;
    return &native_frame;
}
static SDL_Surface *SDL_DuplicateSurface(SDL_Surface *source)
{
    assert(source == &native_frame && borrowed);
    SDL_Surface *surface = SDL_malloc(sizeof(*surface));
    if (surface) *surface = *source;
    return surface;
}
static void SDL_ReleaseCameraFrame(SDL_Camera *cam, SDL_Surface *frame)
{
    (void)cam;
    assert(frame == &native_frame && borrowed);
    borrowed = 0;
    ++releases;
    SDL_ClearError();
}
static void SDL_DestroySurface(SDL_Surface *surface)
{
    assert(surface != &native_frame);
    ++destroyed;
    SDL_free(surface);
}

typedef struct { int empty; } SDL_Environment;
static char **SDL_GetEnvironmentVariables(SDL_Environment *env)
{
    char **items = SDL_malloc(3 * sizeof(*items));
    if (!items) return NULL;
    items[0] = env->empty ? NULL : "A=hello";
    items[1] = "B=";
    items[2] = NULL;
    return items;
}

typedef struct { int mode, code; } SDL_Process;
typedef unsigned SDL_PropertiesID;
#define SDL_PROP_PROCESS_CREATE_ARGS_POINTER "args"
#define SDL_PROP_PROCESS_CREATE_ENVIRONMENT_POINTER "env"
static SDL_Process process;
static const char *const *saved_args;
static SDL_Environment *saved_env;
static int props_live, property_fail, process_starts;
static SDL_PropertiesID SDL_CreateProperties(void)
{
    ++props_live;
    saved_args = NULL;
    saved_env = NULL;
    return 1;
}
static bool SDL_SetPointerProperty(SDL_PropertiesID props, const char *key, void *value)
{
    assert(props == 1 && props_live == 1);
    if (property_fail) return SDL_SetError("property failure");
    if (!strcmp(key, "args")) saved_args = value;
    else saved_env = value;
    return true;
}
static void SDL_DestroyProperties(SDL_PropertiesID props)
{
    assert(props == 1 && props_live == 1);
    --props_live;
    SDL_ClearError();
}
static SDL_Process *SDL_CreateProcess(const char *const *args, bool pipes)
{
    assert(!pipes && args && !strcmp(args[0], "program") && !strcmp(args[1], "literal arg") && !args[2]);
    ++process_starts;
    return &process;
}
static SDL_Process *SDL_CreateProcessWithProperties(SDL_PropertiesID props)
{
    assert(props == 1 && saved_args && saved_env);
    return SDL_CreateProcess(saved_args, false);
}
static bool SDL_WaitProcess(SDL_Process *p, bool block, int *code)
{
    if (p->mode == -1) return SDL_SetError("wait failure");
    if (!p->mode) { assert(!block); return false; }
    *code = p->code;
    return true;
}

typedef struct { int valid; } SDL_SharedObject;
typedef void (*SDL_FunctionPointer)(void);
static void mock_function(void) {}
static SDL_FunctionPointer SDL_LoadFunction(SDL_SharedObject *obj, const char *name)
{
    if (obj->valid && !strcmp(name, "present")) return mock_function;
    SDL_SetError("missing symbol");
    return NULL;
}

static char **SDL_GetClipboardMimeTypes(size_t *count)
{
    char **items = SDL_malloc(2 * sizeof(*items));
    if (!items) return NULL;
    *count = 1;
    items[0] = "application/octet-stream";
    items[1] = NULL;
    return items;
}
static void *SDL_GetClipboardData(const char *mime, size_t *size)
{
    if (strcmp(mime, "application/octet-stream")) { SDL_SetError("missing MIME"); return NULL; }
    uint8_t *data = SDL_malloc(3);
    if (data) { data[0] = 23; data[1] = 0; data[2] = 255; *size = 3; }
    return data;
}
static void *SDL_memcpy(void *dest, const void *source, size_t n) { return memcpy(dest, source, n); }

#include "../scripts/remaining-bridge.c"

int main(void)
{
    IdrisCameraFormats *formats = remaining_camera_formats(1, 1);
    assert(formats && formats->count == 1 && live == 2);
    int64_t *snapshot = remaining_camera_spec(formats->items[0]);
    assert(snapshot && snapshot[2] == 640 && snapshot[4] == 30000 && snapshot[5] == 1001);
    SDL_free(snapshot);
    remaining_camera_formats_free(formats);
    assert(!remaining_camera_formats(1, 0));
    assert(!remaining_camera_formats(1, 4097));
    assert(!remaining_camera_formats(99, 2));
    fail_after = 1;
    assert(!remaining_camera_formats(1, 1) && live == 0);
    fail_after = -1;

    SDL_Camera camera = { 0 };
    SDL_SetError("stale error");
    IdrisCameraCopy *copy = remaining_camera_copy(&camera);
    assert(copy && !copy->surface && !*SDL_GetError());
    remaining_camera_copy_free(copy);
    camera.mode = -1;
    assert(!remaining_camera_copy(&camera) && !live);
    camera.mode = 1;
    fail_after = 1;
    assert(!remaining_camera_copy(&camera) && releases == 1 && !borrowed && !live);
    assert(!strcmp(SDL_GetError(), "mock allocation failure"));
    fail_after = -1;
    copy = remaining_camera_copy(&camera);
    assert(copy && copy->timestamp == 123456 && !borrowed && releases == 2);
    SDL_Surface *owned = remaining_camera_copy_take(copy);
    assert(owned && owned->token == 42 && !copy->surface && !remaining_camera_copy_take(copy));
    remaining_camera_copy_free(copy);
    assert(!destroyed && live == 1);
    SDL_DestroySurface(owned);
    copy = remaining_camera_copy(&camera);
    remaining_camera_copy_free(copy);
    assert(destroyed == 2 && releases == 3 && !live);

    SDL_Environment env = { 0 };
    IdrisEnvironmentList *list = remaining_environment_list(&env, 2);
    assert(list && list->count == 2 && !strcmp(list->items[1], "B="));
    remaining_environment_list_free(list);
    assert(!remaining_environment_list(&env, 1));
    fail_after = 1;
    assert(!remaining_environment_list(&env, 2) && !live);
    fail_after = -1;
    env.empty = 1;
    list = remaining_environment_list(&env, 0);
    assert(list && !list->count);
    remaining_environment_list_free(list);

    assert(!remaining_argv(0) && !remaining_argv(257));
    fail_after = 1;
    assert(!remaining_argv(2) && !live);
    fail_after = -1;
    IdrisArgv *args = remaining_argv(2);
    assert(args && !args->items[2]);
    assert(!remaining_process_start(args, NULL));
    char arg[] = "literal arg";
    assert(remaining_argv_set(args, 0, "program"));
    assert(!remaining_argv_set(args, 0, "duplicate"));
    assert(!remaining_argv_set(args, 2, "bad index"));
    fail_after = 0;
    assert(!remaining_argv_set(args, 1, arg) && !args->items[1]);
    fail_after = -1;
    assert(remaining_argv_set(args, 1, arg));
    arg[0] = 'X';
    assert(remaining_process_start(args, NULL) == &process);
    assert(remaining_process_start(args, &env) == &process && !props_live);
    property_fail = 1;
    assert(!remaining_process_start(args, &env) && !props_live);
    assert(!strcmp(SDL_GetError(), "property failure") && process_starts == 2);
    remaining_argv_free(args);
    assert(!live);
    process.mode = 0;
    SDL_SetError("stale");
    int64_t *status = remaining_process_status(&process, false);
    assert(status && !status[0]);
    SDL_free(status);
    process.mode = 1;
    process.code = -255;
    status = remaining_process_status(&process, true);
    assert(status && status[0] && status[1] == -255);
    SDL_free(status);
    process.mode = -1;
    assert(!remaining_process_status(&process, false) && !live);

    SDL_SharedObject object = { 1 };
    assert(!remaining_symbol(&object, "missing"));
    IdrisFunctionSlot *slot = remaining_symbol(&object, "present");
    assert(slot && slot->function == mock_function);
    slot->function();
    SDL_free(slot);
    IdrisClipboardTypes *types = remaining_clipboard_types(1);
    assert(types && types->count == 1);
    remaining_clipboard_types_free(types);
    assert(!remaining_clipboard_types(0) && !live);
    fail_after = 1;
    assert(!remaining_clipboard_types(1) && !live);
    fail_after = -1;
    assert(!remaining_clipboard_data("missing", 3));
    assert(!remaining_clipboard_data("application/octet-stream", 2) && !live);
    fail_after = 1;
    assert(!remaining_clipboard_data("application/octet-stream", 3) && !live);
    fail_after = -1;
    IdrisClipboardData *data = remaining_clipboard_data("application/octet-stream", 3);
    assert(data && data->size == 3);
    uint8_t dest[5] = { 99, 99, 99, 99, 99 };
    assert(!remaining_clipboard_copy(data, dest, 5, 3) && dest[3] == 99);
    assert(remaining_clipboard_copy(data, dest, 5, 1));
    assert(dest[0] == 99 && dest[1] == 23 && dest[2] == 0 && dest[3] == 255 && dest[4] == 99);
    remaining_clipboard_data_free(data);
    assert(!live);
    puts("Native remaining API bridge mock checks PASSED");
    return 0;
}
