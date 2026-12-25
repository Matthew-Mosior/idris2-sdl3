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

/* Phase 7A. Native producers never call Scheme, allocate, or wait for a queue. */
#include <stdatomic.h>
#include <string.h>

#define IDRIS_CALLBACK_SLOTS 32
#define IDRIS_CALLBACK_MAX_CAPACITY 4096
#define IDRIS_CALLBACK_TEXT 512

typedef struct IdrisCallbackNotice {
    uint32_t code;
    uint64_t timestamp;
    int32_t first, second;
    uint32_t truncated;
    char text[IDRIS_CALLBACK_TEXT];
} IdrisCallbackNotice;

typedef struct IdrisCallbackQueue {
    uintptr_t token;
    uint32_t kind, capacity, head, count;
    uint64_t dropped;
    SDL_AudioStream *stream;
    SDL_LogOutputFunction previous_log;
    void *previous_log_data;
    IdrisCallbackNotice *ring;
    IdrisCallbackNotice current;
    uint64_t stats[2];
} IdrisCallbackQueue;

/* Only the main thread opens/closes and reads queues. Producers may run on any
 * thread. The registry lock protects lookup, enqueue and detachment together.
 * Userdata is an opaque non-reused integer cookie, not a dereferenceable pointer:
 * even a late callback after deregistration cannot access freed queue storage. */
static SDL_SpinLock callback_lock;
static IdrisCallbackQueue *callback_slots[IDRIS_CALLBACK_SLOTS];
static uintptr_t callback_next_token;
static _Atomic uint32_t callback_contention;

static void *callback_cookie(const IdrisCallbackQueue *q)
{
    return (void *)q->token;
}

static void callback_enqueue(void *cookie, const IdrisCallbackNotice *notice)
{
    if (!SDL_TryLockSpinlock(&callback_lock)) {
        atomic_fetch_add_explicit(&callback_contention, 1, memory_order_relaxed);
        return;
    }
    for (uint32_t i = 0; i < IDRIS_CALLBACK_SLOTS; ++i) {
        IdrisCallbackQueue *q = callback_slots[i];
        if (!q || q->token != (uintptr_t)cookie) continue;
        if (q->count == q->capacity) {
            if (q->dropped != UINT64_MAX) ++q->dropped;
        } else {
            q->ring[(q->head + q->count) % q->capacity] = *notice;
            ++q->count;
        }
        break;
    }
    SDL_UnlockSpinlock(&callback_lock);
}

static bool SDLCALL callback_event(void *cookie, SDL_Event *event)
{
    IdrisCallbackNotice notice = {0};
    notice.code = event->type;
    notice.timestamp = event->common.timestamp;
    callback_enqueue(cookie, &notice);
    return true;
}

static void SDLCALL callback_log(void *cookie, int category, SDL_LogPriority priority, const char *message)
{
    IdrisCallbackNotice notice = {0};
    notice.first = category;
    notice.code = (uint32_t)priority;
    if (message) {
        size_t n = 0;
        while (n < IDRIS_CALLBACK_TEXT - 1 && message[n]) ++n;
        if (message[n]) {
            notice.truncated = 1;
            /* For valid UTF-8 input, never cut inside a multibyte sequence. */
            while (n > 0 && ((unsigned char)message[n] & 0xc0) == 0x80) --n;
        }
        memcpy(notice.text, message, n);
        notice.text[n] = '\0';
    }
    callback_enqueue(cookie, &notice);
}

static void SDLCALL callback_audio(void *cookie, SDL_AudioStream *stream, int additional, int total)
{
    (void)stream;
    IdrisCallbackNotice notice = {0};
    notice.first = additional;
    notice.second = total;
    callback_enqueue(cookie, &notice);
}

static IdrisCallbackQueue *callback_new(uint32_t kind, SDL_AudioStream *stream, uint32_t capacity)
{
    if (!capacity || capacity > IDRIS_CALLBACK_MAX_CAPACITY) {
        SDL_SetError("Callback capacity must be 1..4096");
        return NULL;
    }
    IdrisCallbackQueue *q = SDL_calloc(1, sizeof(*q));
    if (!q) { SDL_SetError("Unable to allocate callback queue"); return NULL; }
    q->ring = SDL_calloc(capacity, sizeof(*q->ring));
    if (!q->ring) { SDL_free(q); SDL_SetError("Unable to allocate callback ring"); return NULL; }
    q->kind = kind;
    q->capacity = capacity;
    q->stream = stream;
    int free_slot = -1;
    bool duplicate = false;
    SDL_LockSpinlock(&callback_lock);
    for (int i = 0; i < IDRIS_CALLBACK_SLOTS; ++i) {
        IdrisCallbackQueue *other = callback_slots[i];
        if (!other) { if (free_slot < 0) free_slot = i; continue; }
        /* Multiple event watches are independent. Log and each audio direction
         * are exclusive within the binding. */
        if (kind != 0 && other->kind == kind && other->stream == stream) duplicate = true;
    }
    if (!duplicate && free_slot >= 0 && callback_next_token != UINTPTR_MAX) {
        q->token = ++callback_next_token;
        callback_slots[free_slot] = q;
    }
    SDL_UnlockSpinlock(&callback_lock);
    if (!q->token) {
        SDL_free(q->ring); SDL_free(q);
        SDL_SetError("%s", duplicate ? "Callback already registered" : "Callback registry exhausted");
        return NULL;
    }
    return q;
}

static void callback_detach(IdrisCallbackQueue *q)
{
    SDL_LockSpinlock(&callback_lock);
    for (uint32_t i = 0; i < IDRIS_CALLBACK_SLOTS; ++i) {
        if (callback_slots[i] == q) { callback_slots[i] = NULL; break; }
    }
    SDL_UnlockSpinlock(&callback_lock);
}

static void callback_free(IdrisCallbackQueue *q)
{
    SDL_free(q->ring);
    SDL_free(q);
}

static IdrisCallbackQueue *callback_open(uint32_t kind, SDL_AudioStream *stream, uint32_t capacity)
{
    if (kind > 3 || (kind >= 2 && !stream)) {
        SDL_SetError("Invalid callback source");
        return NULL;
    }
    IdrisCallbackQueue *q = callback_new(kind, stream, capacity);
    if (!q) return NULL;
    bool ok = true;
    switch (kind) {
    case 0: ok = SDL_AddEventWatch(callback_event, callback_cookie(q)); break;
    case 1:
        SDL_GetLogOutputFunction(&q->previous_log, &q->previous_log_data);
        SDL_SetLogOutputFunction(callback_log, callback_cookie(q));
        break;
    case 2: ok = SDL_SetAudioStreamGetCallback(stream, callback_audio, callback_cookie(q)); break;
    case 3: ok = SDL_SetAudioStreamPutCallback(stream, callback_audio, callback_cookie(q)); break;
    }
    if (!ok) {
        callback_detach(q);
        callback_free(q);
        return NULL;
    }
    return q;
}

static bool callback_close(IdrisCallbackQueue *q)
{
    /* Detach before SDL deregistration, which may acquire its own locks.
     * Never hold the registry lock across an SDL operation that can call back. */
    callback_detach(q);
    bool ok = true;
    switch (q->kind) {
    case 0: SDL_RemoveEventWatch(callback_event, callback_cookie(q)); break;
    case 1: {
        SDL_LogOutputFunction current = NULL;
        void *data = NULL;
        SDL_GetLogOutputFunction(&current, &data);
        if (current == callback_log && data == callback_cookie(q))
            SDL_SetLogOutputFunction(q->previous_log, q->previous_log_data);
        else
            ok = SDL_SetError("Log callback changed outside binding scope");
        break;
    }
    case 2: ok = SDL_SetAudioStreamGetCallback(q->stream, NULL, NULL); break;
    case 3: ok = SDL_SetAudioStreamPutCallback(q->stream, NULL, NULL); break;
    }
    callback_free(q);
    return ok;
}

static IdrisCallbackNotice *callback_pop(IdrisCallbackQueue *q)
{
    IdrisCallbackNotice *result = NULL;
    SDL_LockSpinlock(&callback_lock);
    if (q->count) {
        q->current = q->ring[q->head];
        q->head = (q->head + 1) % q->capacity;
        --q->count;
        result = &q->current;
    }
    SDL_UnlockSpinlock(&callback_lock);
    return result;
}

static uint64_t *callback_stats(IdrisCallbackQueue *q)
{
    SDL_LockSpinlock(&callback_lock);
    q->stats[0] = q->count;
    q->stats[1] = q->dropped;
    SDL_UnlockSpinlock(&callback_lock);
    return q->stats;
}

/* Synchronous filter decisions use only an immutable native scalar cookie.
 * No dynamic callback state, waiting, or cross-thread Scheme call. Existing
 * filters are not replaced. Filter registration is main-thread-exclusive. */
static SDL_EventFilter installed_filter;
static void *installed_filter_data;

static bool SDLCALL callback_filter_drop(void *cookie, SDL_Event *e)
{
    return e->type != (uint32_t)(uintptr_t)cookie;
}

static bool SDLCALL callback_filter_allow(void *cookie, SDL_Event *e)
{
    return e->type == (uint32_t)(uintptr_t)cookie;
}

static bool callback_filter_open(uint32_t mode, uint32_t event_type)
{
    SDL_EventFilter current = NULL;
    void *data = NULL;
    if (mode > 1 || event_type >= SDL_EVENT_LAST || event_type == 0)
        return SDL_SetError("Invalid event filter policy");
    if (installed_filter || SDL_GetEventFilter(&current, &data))
        return SDL_SetError("Event filter already registered");
    installed_filter = mode == 0 ? callback_filter_drop : callback_filter_allow;
    installed_filter_data = (void *)(uintptr_t)event_type;
    SDL_SetEventFilter(installed_filter, installed_filter_data);
    return true;
}

static bool callback_filter_close(void)
{
    SDL_EventFilter current = NULL;
    void *data = NULL;
    if (!installed_filter) return SDL_SetError("No owned event filter");
    bool ours = SDL_GetEventFilter(&current, &data) &&
        current == installed_filter && data == installed_filter_data;
    if (ours) SDL_SetEventFilter(NULL, NULL);
    installed_filter = NULL;
    installed_filter_data = NULL;
    return ours ? true : SDL_SetError("Event filter changed outside binding scope");
}


/* Native workers never call a managed closure. Only the owning thread accesses
 * the control block's thread handle and cached result. */
typedef struct IdrisNativeThread {
    SDL_Thread *thread;
    SDL_ThreadFunction entry;
    void *userdata;
    uint32_t kind, count;
    int value, status;
} IdrisNativeThread;

/* Avoid signed C overflow even on SDL backends with CAS implementations. */
static int add_native_atomic_int(SDL_AtomicInt *cell, int delta)
{
    int previous, next;
    do {
        previous = SDL_GetAtomicInt(cell);
        int64_t sum = (int64_t)previous + delta;
        if (sum > INT32_MAX) sum -= INT64_C(4294967296);
        if (sum < INT32_MIN) sum += INT64_C(4294967296);
        next = (int)sum;
    } while (!SDL_CompareAndSwapAtomicInt(cell, previous, next));
    return previous;
}

static int SDLCALL run_native_thread(void *userdata)
{
    IdrisNativeThread *job = userdata;
    switch (job->kind) {
    case 0:
        SDL_Delay(job->count);
        return job->value;
    case 1:
        for (uint32_t i = 0; i < job->count; ++i)
            add_native_atomic_int(job->userdata, job->value);
        return 0;
    case 2:
        SDL_Delay(job->count);
        SDL_SignalSemaphore(job->userdata);
        return 0;
    case 3:
        return SDL_WaitSemaphoreTimeout(job->userdata, (Sint32)job->count) ? 0 : 1;
    case 4:
        return job->entry(job->userdata);
    default:
        return -1;
    }
}

static IdrisNativeThread *start_native_thread(const char *name, uint32_t kind,
                                             void *data, uint32_t count, int value)
{
    if (!name || !*name || kind > 4 ||
        (kind != 0 && !data) ||
        (kind == 1 && count > 10000000) ||
        (kind != 1 && count > 60000)) {
        SDL_SetError("Invalid native thread job");
        return NULL;
    }
    IdrisNativeThread *job = SDL_calloc(1, sizeof(*job));
    if (!job) return NULL;
    job->kind = kind;
    job->count = count;
    job->value = value;
    job->userdata = data;
    if (kind == 4) {
        const IdrisSDLNativeTask *task = data;
        if (!task->entry) {
            SDL_free(job);
            SDL_SetError("Missing native thread entry");
            return NULL;
        }
        job->entry = task->entry;
        job->userdata = task->userdata;
    }
    job->thread = SDL_CreateThread(run_native_thread, name, job);
    if (!job->thread) {
        SDL_free(job);
        return NULL;
    }
    return job;
}

static int join_native_thread(IdrisNativeThread *job)
{
    if (job->thread) {
        SDL_WaitThread(job->thread, &job->status);
        job->thread = NULL;
    }
    return job->status;
}

/* One lazily initialized SDL TLS key for the entire binding. Each native
 * thread owns its own numeric cell and SDL frees it at thread exit. */
typedef struct IdrisThreadLocal {
    uint64_t value;
    bool present;
} IdrisThreadLocal;

static SDL_TLSID idris_thread_local_key;

static void SDLCALL free_thread_local(void *data)
{
    SDL_free(data);
}

static bool set_thread_local(uint64_t value)
{
    IdrisThreadLocal *cell = SDL_GetTLS(&idris_thread_local_key);
    if (!cell) {
        cell = SDL_calloc(1, sizeof(*cell));
        if (!cell) return false;
        if (!SDL_SetTLS(&idris_thread_local_key, cell, free_thread_local)) {
            SDL_free(cell);
            return false;
        }
    }
    cell->value = value;
    cell->present = true;
    return true;
}


/* Only the owning main thread accesses these records. SDL workers access
 * the native task buffer, never an Idris value or the queue bookkeeping. */
typedef struct IdrisAsyncFile {
    struct IdrisAsyncFile *next;
    SDL_AsyncIO *file;
    uint64_t id;
    bool readable, writable;
} IdrisAsyncFile;

typedef struct IdrisAsyncTask {
    struct IdrisAsyncTask *next;
    uint64_t id, file_id, offset, requested, transferred, reserved;
    uint32_t kind, result;
    void *buffer;
    char *diagnostic;
} IdrisAsyncTask;

typedef struct IdrisAsyncQueue {
    SDL_AsyncIOQueue *queue;
    IdrisAsyncFile *files;
    IdrisAsyncTask *pending;
    uint64_t serial, bytes, budget;
    uint32_t count, limit, file_count, file_limit, closing;
    bool take_failed;
} IdrisAsyncQueue;

static IdrisAsyncQueue *async_queue_create(uint32_t limit, uint64_t budget, uint32_t file_limit)
{
    if (!limit || limit > 1024 || !budget || budget > UINT64_C(1073741824) ||
        !file_limit || file_limit > 256) {
        SDL_SetError("Invalid async queue limits");
        return NULL;
    }
    IdrisAsyncQueue *q = SDL_calloc(1, sizeof(*q));
    if (!q) return NULL;
    q->queue = SDL_CreateAsyncIOQueue();
    if (!q->queue) { SDL_free(q); return NULL; }
    q->limit = limit;
    q->budget = budget;
    q->file_limit = file_limit;
    return q;
}

static IdrisAsyncFile **async_file_slot(IdrisAsyncQueue *q, uint64_t id)
{
    IdrisAsyncFile **slot = &q->files;
    while (*slot && (*slot)->id != id) slot = &(*slot)->next;
    return slot;
}

static uint64_t async_file_open(IdrisAsyncQueue *q, const char *path, uint32_t mode)
{
    static const char *modes[] = { "r", "w", "r+", "w+" };
    if (!path || !*path || mode >= 4 || q->file_count >= q->file_limit ||
        q->serial == UINT64_MAX) {
        SDL_SetError("Invalid async file or file limit reached");
        return 0;
    }
    IdrisAsyncFile *f = SDL_calloc(1, sizeof(*f));
    if (!f) return 0;
    f->file = SDL_AsyncIOFromFile(path, modes[mode]);
    if (!f->file) { SDL_free(f); return 0; }
    f->readable = mode != 1;
    f->writable = mode != 0;
    f->id = ++q->serial;
    f->next = q->files;
    q->files = f;
    ++q->file_count;
    return f->id;
}

static IdrisAsyncTask *async_task_new(IdrisAsyncQueue *q, uint32_t kind,
                                    uint64_t file_id, uint64_t offset, uint64_t size)
{
    if (q->count >= q->limit || q->serial == UINT64_MAX ||
        size > SIZE_MAX || size > q->budget - q->bytes ||
        offset > UINT64_MAX - size) {
        SDL_SetError("Async task limit, byte budget or range exceeded");
        return NULL;
    }
    IdrisAsyncTask *t = SDL_calloc(1, sizeof(*t));
    if (!t) return NULL;
    t->id = ++q->serial;
    t->kind = kind;
    t->file_id = file_id;
    t->offset = offset;
    t->requested = size;
    t->reserved = size;
    if (size) {
        t->buffer = SDL_malloc((size_t)size);
        if (!t->buffer) { SDL_free(t); return NULL; }
    }
    return t;
}

static void async_task_free(IdrisAsyncTask *t)
{
    SDL_free(t->buffer);
    SDL_free(t->diagnostic);
    SDL_free(t);
}

static uint64_t async_task_commit(IdrisAsyncQueue *q, IdrisAsyncTask *t, bool submitted)
{
    if (!submitted) { async_task_free(t); return 0; }
    t->next = q->pending;
    q->pending = t;
    ++q->count;
    q->bytes += t->reserved;
    return t->id;
}

static uint64_t async_submit_transfer(IdrisAsyncQueue *q, uint64_t file_id, uint32_t kind,
                                      uint64_t offset, uint64_t size, const void *source)
{
    IdrisAsyncFile *f = *async_file_slot(q, file_id);
    if (!f || kind > 1 || !size || (kind == 0 && !f->readable) || (kind == 1 && (!source || !f->writable))) {
        SDL_SetError("Invalid async transfer or closed file");
        return 0;
    }
    IdrisAsyncTask *t = async_task_new(q, kind, file_id, offset, size);
    if (!t) return 0;
    bool submitted;
    if (kind == 1) {
        SDL_memcpy(t->buffer, source, (size_t)size);
        submitted = SDL_WriteAsyncIO(f->file, t->buffer, offset, size, q->queue, t);
    } else {
        submitted = SDL_ReadAsyncIO(f->file, t->buffer, offset, size, q->queue, t);
    }
    return async_task_commit(q, t, submitted);
}

static uint64_t async_submit_close(IdrisAsyncQueue *q, uint64_t file_id, bool flush)
{
    IdrisAsyncFile **slot = async_file_slot(q, file_id);
    IdrisAsyncFile *f = *slot;
    if (!f) { SDL_SetError("Async file is closed"); return 0; }
    IdrisAsyncTask *t = async_task_new(q, 2, file_id, 0, 0);
    if (!t) return 0;
    bool submitted = SDL_CloseAsyncIO(f->file, flush, q->queue, t);
    if (submitted) {
        *slot = f->next;
        --q->file_count;
        SDL_free(f);
    }
    return async_task_commit(q, t, submitted);
}

static uint64_t async_submit_load(IdrisAsyncQueue *q, const char *path)
{
    if (!path || !*path) { SDL_SetError("Invalid async load path"); return 0; }
    /* SDL itself allocates the whole file. This is explicitly unsafe with
     * untrusted file sizes and is NOT covered by q->budget. */
    IdrisAsyncTask *t = async_task_new(q, 3, 0, 0, 0);
    if (!t) return 0;
    return async_task_commit(q, t, SDL_LoadFileAsync(path, q->queue, t));
}

static uint32_t async_result_tag(SDL_AsyncIOResult result)
{
    switch (result) {
    case SDL_ASYNCIO_COMPLETE: return 0;
    case SDL_ASYNCIO_FAILURE: return 1;
    case SDL_ASYNCIO_CANCELED: return 2;
    default: return 3;
    }
}

/* Harvest only after SDL has finished accessing the buffer. Completion
 * storage remains charged to the queue until the receiver releases it. */
static IdrisAsyncTask *async_take(IdrisAsyncQueue *q, int32_t timeout)
{
    SDL_AsyncIOOutcome out;
    q->take_failed = false;
    SDL_ClearError();
    bool found = timeout == 0 ? SDL_GetAsyncIOResult(q->queue, &out) :
                                SDL_WaitAsyncIOResult(q->queue, &out, timeout);
    if (!found) { q->take_failed = *SDL_GetError() != 0; return NULL; }
    IdrisAsyncTask **slot = &q->pending;
    while (*slot && *slot != out.userdata) slot = &(*slot)->next;
    if (!*slot) { q->take_failed = true; SDL_SetError("Unexpected async completion identity"); return NULL; }
    IdrisAsyncTask *t = *slot;
    *slot = t->next;
    t->next = NULL;
    t->result = async_result_tag(out.result);
    if (t->result == 1 && *SDL_GetError()) t->diagnostic = copy_string(SDL_GetError());
    if ((t->kind == 0 || t->kind == 3) && out.type != SDL_ASYNCIO_TASK_READ) t->result = 3;
    if (t->kind == 1 && out.type != SDL_ASYNCIO_TASK_WRITE) t->result = 3;
    if (t->kind == 2 && out.type != SDL_ASYNCIO_TASK_CLOSE) t->result = 3;
    t->transferred = t->kind == 2 ? 0 : out.bytes_transferred;
    if (t->kind == 3) {
        t->buffer = out.buffer;
        t->requested = out.bytes_requested;
        t->offset = out.offset;
        if (t->transferred > SIZE_MAX || (t->transferred && !t->buffer)) t->result = 3;
    } else if (t->kind < 2 &&
               (out.buffer != t->buffer || t->transferred > t->requested)) {
        t->result = 3;
    }
    return t;
}

static void async_release(IdrisAsyncQueue *q, IdrisAsyncTask *t)
{
    --q->count;
    q->bytes -= t->reserved;
    async_task_free(t);
}

static bool async_copy_read(IdrisAsyncTask *t, uint64_t source_offset,
                            void *dest, uint64_t capacity, uint64_t dest_offset, uint64_t size)
{
    if ((t->kind != 0 && t->kind != 3) || t->result != 0 ||
        t->transferred > SIZE_MAX || capacity > SIZE_MAX ||
        source_offset > t->transferred || size > t->transferred - source_offset ||
        dest_offset > capacity || size > capacity - dest_offset ||
        (size && (!dest || !t->buffer)))
        return SDL_SetError("Invalid async read completion copy");
    if (size) SDL_memcpy((uint8_t *)dest + (size_t)dest_offset,
                         (const uint8_t *)t->buffer + (size_t)source_offset, (size_t)size);
    return true;
}

/* Wait for submitted work before opening more cleanup tasks. A false wait
 * with an SDL error triggers the conservative destroy fallback below. */
static bool async_drain(IdrisAsyncQueue *q, bool *clean)
{
    while (q->pending || q->closing) {
        SDL_ClearError();
        SDL_AsyncIOOutcome out;
        if (!SDL_WaitAsyncIOResult(q->queue, &out, -1)) {
            if (*SDL_GetError()) return false;
            SDL_Delay(1);
            continue; /* A signal/spurious wake is not a completion. */
        }
        if (out.result != SDL_ASYNCIO_COMPLETE) *clean = false;
        if (!out.userdata) {
            if (q->closing) --q->closing;
            continue;
        }
        IdrisAsyncTask **slot = &q->pending;
        while (*slot && *slot != out.userdata) slot = &(*slot)->next;
        if (!*slot) { *clean = false; continue; }
        IdrisAsyncTask *t = *slot;
        *slot = t->next;
        if (t->kind == 3) t->buffer = out.buffer;
        async_release(q, t);
    }
    return true;
}

static void async_auto_close(IdrisAsyncQueue *q)
{
    IdrisAsyncFile **slot = &q->files;
    while (*slot) {
        IdrisAsyncFile *f = *slot;
        if (SDL_CloseAsyncIO(f->file, f->writable, q->queue, NULL)) {
            *slot = f->next;
            ++q->closing;
            SDL_free(f);
        } else {
            slot = &f->next;
        }
    }
}

static bool async_queue_destroy(IdrisAsyncQueue *q)
{
    bool clean = true;
    /* Close is ordered after earlier file operations by SDL. Retry failed
     * close submissions once after draining to alleviate queue pressure. */
    async_auto_close(q);
    if (!async_drain(q, &clean)) clean = false;
    async_auto_close(q);
    if (!async_drain(q, &clean)) clean = false;
    if (q->files) clean = false;
    /* SDL blocks for outstanding tasks and frees unharvested load buffers.
     * Our transfer storage must remain valid until AFTER this call. */
    SDL_DestroyAsyncIOQueue(q->queue);
    while (q->pending) {
        IdrisAsyncTask *t = q->pending;
        q->pending = t->next;
        async_task_free(t);
    }
    while (q->files) {
        IdrisAsyncFile *f = q->files;
        q->files = f->next;
        /* Both close submissions failed. SDL has no synchronous close or
         * free operation for this handle. Report failure, never use/free it. */
        SDL_free(f);
    }
    SDL_free(q);
    if (!clean) return SDL_SetError("Async queue cleanup or unobserved task failed");
    return true;
}


/* Platform snapshots are decoded on the owning thread and then freed. */
typedef struct IdrisLocaleList {
    SDL_Locale **locales;
    uint32_t count;
} IdrisLocaleList;

static IdrisLocaleList *platform_locales(uint32_t maximum)
{
    if (maximum > 4096) {
        SDL_SetError("Locale limit exceeds 4096");
        return NULL;
    }
    int count = 0;
    SDL_Locale **locales = SDL_GetPreferredLocales(&count);
    if (!locales) return NULL;
    if (count < 0 || (uint32_t)count > maximum) {
        SDL_free(locales);
        SDL_SetError("Preferred locales exceed the caller limit");
        return NULL;
    }
    for (int i = 0; i < count; ++i) {
        if (!locales[i] || !locales[i]->language) {
            SDL_free(locales);
            SDL_SetError("Invalid native preferred locale");
            return NULL;
        }
    }
    IdrisLocaleList *snapshot = SDL_malloc(sizeof(*snapshot));
    if (!snapshot) { SDL_free(locales); return NULL; }
    snapshot->locales = locales;
    snapshot->count = (uint32_t)count;
    return snapshot;
}

static void platform_locales_free(IdrisLocaleList *snapshot)
{
    SDL_free(snapshot->locales);
    SDL_free(snapshot);
}

static int64_t *platform_power(void)
{
    int seconds = -1, percent = -1;
    SDL_PowerState state = SDL_GetPowerInfo(&seconds, &percent);
    if (state == SDL_POWERSTATE_ERROR) return NULL;
    int64_t *result = SDL_malloc(3 * sizeof(*result));
    if (!result) return NULL;
    switch (state) {
    case SDL_POWERSTATE_ON_BATTERY: result[0] = 1; break;
    case SDL_POWERSTATE_NO_BATTERY: result[0] = 2; break;
    case SDL_POWERSTATE_CHARGING: result[0] = 3; break;
    case SDL_POWERSTATE_CHARGED: result[0] = 4; break;
    default: result[0] = 0; break;
    }
    result[1] = seconds >= 0 ? seconds : -1;
    result[2] = percent >= 0 && percent <= 100 ? percent : -1;
    return result;
}

static const char *platform_metadata_key(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_PROP_APP_METADATA_NAME_STRING;
    case 1: return SDL_PROP_APP_METADATA_VERSION_STRING;
    case 2: return SDL_PROP_APP_METADATA_IDENTIFIER_STRING;
    case 3: return SDL_PROP_APP_METADATA_CREATOR_STRING;
    case 4: return SDL_PROP_APP_METADATA_COPYRIGHT_STRING;
    case 5: return SDL_PROP_APP_METADATA_URL_STRING;
    case 6: return SDL_PROP_APP_METADATA_TYPE_STRING;
    default: return NULL;
    }
}

static bool platform_loop_active;

/* Empty clipboard text is legitimate. SDL also returns empty on failures,
 * distinguish a reported native error without relying on a stale error. */
static char *platform_clipboard_text(bool primary)
{
    SDL_ClearError();
    char *text = primary ? SDL_GetPrimarySelectionText() : SDL_GetClipboardText();
    if (!text) return NULL;
    if (!*text && *SDL_GetError()) {
        SDL_free(text);
        return NULL;
    }
    return text;
}

static bool platform_message_box(uint32_t tag, const char *title, const char *message, SDL_Window *parent)
{
    SDL_MessageBoxFlags flags;
    switch (tag) {
    case 0: flags = SDL_MESSAGEBOX_INFORMATION; break;
    case 1: flags = SDL_MESSAGEBOX_WARNING; break;
    case 2: flags = SDL_MESSAGEBOX_ERROR; break;
    default: return SDL_SetError("Invalid message box severity");
    }
    return SDL_ShowSimpleMessageBox(flags, title, message, parent);
}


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


uint64_t idris_sdl3_shimABIFingerprint(void)
{
    return IDRIS_SDL3_ABI_FINGERPRINT;
}

uint32_t idris_sdl3_compiledVersion(void)
{
    return SDL_VERSION;
}

uint32_t idris_sdl3_runtimeVersion(void)
{
    return (uint32_t)SDL_GetVersion();
}

char * idris_sdl3_revision(void)
{
    return copy_string(SDL_GetRevision());
}

char * idris_sdl3_getError(void)
{
    return copy_string(SDL_GetError());
}

uint32_t idris_sdl3_clearError(void)
{
    return SDL_ClearError();
}

uint32_t idris_sdl3_setError(const char * message)
{
    return SDL_SetError("%s", message);
}

uint32_t idris_sdl3_isMainThread(void)
{
    return SDL_IsMainThread();
}

void idris_sdl3_setMainReady(void)
{
    SDL_SetMainReady();
}

void idris_sdl3_enterScope(void)
{
    ++active_scopes;
}

void idris_sdl3_leaveScope(void)
{
    if (active_scopes) --active_scopes; else SDL_SetError("Unbalanced resource scope release");
}

uint32_t idris_sdl3_canShutdown(void)
{
    return active_scopes == 0;
}

uint32_t idris_sdl3_initFlag(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_INIT_AUDIO;
    case 1: return SDL_INIT_VIDEO;
    case 2: return SDL_INIT_JOYSTICK;
    case 3: return SDL_INIT_HAPTIC;
    case 4: return SDL_INIT_GAMEPAD;
    case 5: return SDL_INIT_EVENTS;
    case 6: return SDL_INIT_SENSOR;
    case 7: return SDL_INIT_CAMERA;
    default: return 0;
    }
}

uint32_t idris_sdl3_initSubSystem(uint32_t flags)
{
    return SDL_InitSubSystem(flags);
}

void idris_sdl3_quitSubSystem(uint32_t flags)
{
    SDL_QuitSubSystem(flags);
}

uint32_t idris_sdl3_wasInit(uint32_t flags)
{
    return SDL_WasInit(flags);
}

void idris_sdl3_quit(void)
{
    SDL_Quit();
}

uint32_t idris_sdl3_setMetadata(const char * name, const char * version, const char * identifier)
{
    return SDL_SetAppMetadata(name, version, identifier);
}

uint32_t idris_sdl3_setMetadataProperty(const char * name, const char * value)
{
    return SDL_SetAppMetadataProperty(name, value);
}

char * idris_sdl3_getMetadataProperty(const char * name)
{
    return copy_string(SDL_GetAppMetadataProperty(name));
}

uint32_t idris_sdl3_setHint(const char * name, const char * value)
{
    return SDL_SetHint(name, value);
}

uint32_t idris_sdl3_setHintPriority(const char * name, const char * value, uint32_t priority)
{
    SDL_HintPriority p;
    switch (priority) {
    case 0: p = SDL_HINT_DEFAULT; break;
    case 1: p = SDL_HINT_NORMAL; break;
    case 2: p = SDL_HINT_OVERRIDE; break;
    default: return SDL_SetError("Invalid hint priority");
    }
    return SDL_SetHintWithPriority(name, value, p);
}

char * idris_sdl3_getHint(const char * name)
{
    return copy_string(SDL_GetHint(name));
}

uint32_t idris_sdl3_resetHint(const char * name)
{
    return SDL_ResetHint(name);
}

void idris_sdl3_resetHints(void)
{
    SDL_ResetHints();
}

uint32_t idris_sdl3_logPriority(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_LOG_PRIORITY_TRACE;
    case 1: return SDL_LOG_PRIORITY_VERBOSE;
    case 2: return SDL_LOG_PRIORITY_DEBUG;
    case 3: return SDL_LOG_PRIORITY_INFO;
    case 4: return SDL_LOG_PRIORITY_WARN;
    case 5: return SDL_LOG_PRIORITY_ERROR;
    case 6: return SDL_LOG_PRIORITY_CRITICAL;
    default: return SDL_LOG_PRIORITY_INVALID;
    }
}

void idris_sdl3_logMessage(uint32_t category, uint32_t priority, const char * message)
{
    SDL_LogMessage((int)category, (SDL_LogPriority)priority, "%s", message);
}

void idris_sdl3_setLogPriority(uint32_t category, uint32_t priority)
{
    SDL_SetLogPriority((int)category, (SDL_LogPriority)priority);
}

uint32_t idris_sdl3_getLogPriority(uint32_t category)
{
    return (uint32_t)SDL_GetLogPriority((int)category);
}

void idris_sdl3_resetLogPriorities(void)
{
    SDL_ResetLogPriorities();
}

uint64_t idris_sdl3_ticks(void)
{
    return SDL_GetTicks();
}

uint64_t idris_sdl3_ticksNS(void)
{
    return SDL_GetTicksNS();
}

uint64_t idris_sdl3_performanceCounter(void)
{
    return SDL_GetPerformanceCounter();
}

uint64_t idris_sdl3_performanceFrequency(void)
{
    return SDL_GetPerformanceFrequency();
}

void idris_sdl3_delay(uint32_t ms)
{
    SDL_Delay(ms);
}

void idris_sdl3_delayNS(uint64_t ns)
{
    SDL_DelayNS(ns);
}

uint32_t idris_sdl3_createProperties(void)
{
    return SDL_CreateProperties();
}

void idris_sdl3_destroyProperties(uint32_t id)
{
    SDL_DestroyProperties(id);
}

uint32_t idris_sdl3_hasProperty(uint32_t id, const char * name)
{
    return SDL_HasProperty(id, name);
}

uint32_t idris_sdl3_clearProperty(uint32_t id, const char * name)
{
    return SDL_ClearProperty(id, name);
}

uint32_t idris_sdl3_propertyType(uint32_t id, const char * name)
{
    switch (SDL_GetPropertyType(id, name)) {
    case SDL_PROPERTY_TYPE_POINTER: return 1;
    case SDL_PROPERTY_TYPE_STRING: return 2;
    case SDL_PROPERTY_TYPE_NUMBER: return 3;
    case SDL_PROPERTY_TYPE_FLOAT: return 4;
    case SDL_PROPERTY_TYPE_BOOLEAN: return 5;
    default: return 0;
    }
}

uint32_t idris_sdl3_setStringProperty(uint32_t id, const char * name, const char * value)
{
    return SDL_SetStringProperty(id, name, value);
}

char * idris_sdl3_getStringProperty(uint32_t id, const char * name)
{
    SDL_ClearError();
    if (!SDL_LockProperties(id)) return NULL;
    char *result = copy_string(SDL_GetStringProperty(id, name, NULL));
    SDL_UnlockProperties(id);
    return result;
}

uint32_t idris_sdl3_setNumberProperty(uint32_t id, const char * name, int64_t value)
{
    return SDL_SetNumberProperty(id, name, value);
}

int64_t idris_sdl3_getNumberProperty(uint32_t id, const char * name, int64_t fallback)
{
    return SDL_GetNumberProperty(id, name, fallback);
}

uint32_t idris_sdl3_setFloatProperty(uint32_t id, const char * name, double value)
{
    if (!valid_float(value)) return SDL_SetError("Property cannot be represented as a finite float");
    return SDL_SetFloatProperty(id, name, (float)value);
}

double idris_sdl3_getFloatProperty(uint32_t id, const char * name, double fallback)
{
    return (double)SDL_GetFloatProperty(id, name, (float)fallback);
}

uint32_t idris_sdl3_setBooleanProperty(uint32_t id, const char * name, uint32_t value)
{
    return SDL_SetBooleanProperty(id, name, value != 0);
}

uint32_t idris_sdl3_getBooleanProperty(uint32_t id, const char * name, uint32_t fallback)
{
    return SDL_GetBooleanProperty(id, name, fallback != 0);
}

void idris_sdl3_freeString(char * ptr)
{
    SDL_free(ptr);
}

void * idris_sdl3_alloc(uint64_t size)
{
    if (size > SIZE_MAX) { SDL_SetError("Allocation exceeds size_t"); return NULL; }
    return SDL_calloc(1, size ? (size_t)size : 1);
}

void idris_sdl3_free(void * ptr)
{
    SDL_free(ptr);
}

uint32_t idris_sdl3_isNull(void * ptr)
{
    return ptr == NULL;
}

uint8_t idris_sdl3_readByte(void * ptr, uint64_t offset)
{
    return ((uint8_t *)ptr)[(size_t)offset];
}

void idris_sdl3_writeByte(void * ptr, uint64_t offset, uint8_t value)
{
    ((uint8_t *)ptr)[(size_t)offset] = value;
}

uint32_t idris_sdl3_sizeTBits(void)
{
    return (uint32_t)(sizeof(size_t) * CHAR_BIT);
}

int64_t idris_sdl3_echoSigned(int64_t value)
{
    return value;
}

uint64_t idris_sdl3_echoUnsigned(uint64_t value)
{
    return value;
}

double idris_sdl3_echoDouble(double value)
{
    return value;
}

char * idris_sdl3_echoString(const char * value)
{
    return copy_string(value);
}

int64_t idris_sdl3_videoDriverCount(void)
{
    return SDL_GetNumVideoDrivers();
}

char * idris_sdl3_videoDriver(int64_t index)
{
    return copy_string(SDL_GetVideoDriver((int)index));
}

char * idris_sdl3_currentVideoDriver(void)
{
    return copy_string(SDL_GetCurrentVideoDriver());
}

uint32_t idris_sdl3_enableScreenSaver(void)
{
    return SDL_EnableScreenSaver();
}

uint32_t idris_sdl3_disableScreenSaver(void)
{
    return SDL_DisableScreenSaver();
}

uint32_t idris_sdl3_screenSaverEnabled(void)
{
    return SDL_ScreenSaverEnabled();
}

uint32_t idris_sdl3_systemTheme(void)
{
    switch (SDL_GetSystemTheme()) {
    case SDL_SYSTEM_THEME_LIGHT: return 1;
    case SDL_SYSTEM_THEME_DARK: return 2;
    default: return 0;
    }
}

void * idris_sdl3_displayList(void)
{
    return SDL_GetDisplays(NULL);
}

uint32_t idris_sdl3_displayListCount(void * list)
{
    const SDL_DisplayID *ids = list;
    uint32_t count = 0;
    while (ids[count] != 0) ++count;
    return count;
}

uint32_t idris_sdl3_displayListAt(void * list, uint32_t index)
{
    return ((const SDL_DisplayID *)list)[index];
}

uint32_t idris_sdl3_primaryDisplay(void)
{
    return SDL_GetPrimaryDisplay();
}

char * idris_sdl3_displayName(uint32_t id)
{
    return copy_string(SDL_GetDisplayName(id));
}

double idris_sdl3_displayContentScale(uint32_t id)
{
    return SDL_GetDisplayContentScale(id);
}

uint32_t idris_sdl3_displayOrientation(uint32_t id)
{
    switch (SDL_GetCurrentDisplayOrientation(id)) {
    case SDL_ORIENTATION_LANDSCAPE: return 1;
    case SDL_ORIENTATION_LANDSCAPE_FLIPPED: return 2;
    case SDL_ORIENTATION_PORTRAIT: return 3;
    case SDL_ORIENTATION_PORTRAIT_FLIPPED: return 4;
    default: return 0;
    }
}

uint32_t idris_sdl3_naturalDisplayOrientation(uint32_t id)
{
    switch (SDL_GetNaturalDisplayOrientation(id)) {
    case SDL_ORIENTATION_LANDSCAPE: return 1;
    case SDL_ORIENTATION_LANDSCAPE_FLIPPED: return 2;
    case SDL_ORIENTATION_PORTRAIT: return 3;
    case SDL_ORIENTATION_PORTRAIT_FLIPPED: return 4;
    default: return 0;
    }
}

void * idris_sdl3_displayBounds(uint32_t id)
{
    SDL_Rect rect;
    if (!SDL_GetDisplayBounds(id, &rect)) return NULL;
    return copy_ints4(rect.x, rect.y, rect.w, rect.h);
}

void * idris_sdl3_displayUsableBounds(uint32_t id)
{
    SDL_Rect rect;
    if (!SDL_GetDisplayUsableBounds(id, &rect)) return NULL;
    return copy_ints4(rect.x, rect.y, rect.w, rect.h);
}

uint32_t idris_sdl3_displayForPoint(int64_t x, int64_t y)
{
    SDL_Point point = { (int)x, (int)y };
    return SDL_GetDisplayForPoint(&point);
}

uint32_t idris_sdl3_displayForRect(int64_t x, int64_t y, int64_t w, int64_t h)
{
    SDL_Rect rect = { (int)x, (int)y, (int)w, (int)h };
    return SDL_GetDisplayForRect(&rect);
}

int64_t idris_sdl3_snapshotInt(void * snapshot, uint32_t index)
{
    return ((const int64_t *)snapshot)[index];
}

void * idris_sdl3_desktopDisplayMode(uint32_t id)
{
    return (void *)SDL_GetDesktopDisplayMode(id);
}

void * idris_sdl3_currentDisplayMode(uint32_t id)
{
    return (void *)SDL_GetCurrentDisplayMode(id);
}

void * idris_sdl3_fullscreenDisplayModes(uint32_t id)
{
    return SDL_GetFullscreenDisplayModes(id, NULL);
}

uint32_t idris_sdl3_modeListCount(void * list)
{
    SDL_DisplayMode * const *modes = list;
    uint32_t count = 0;
    while (modes[count] != NULL) ++count;
    return count;
}

void * idris_sdl3_modeListAt(void * list, uint32_t index)
{
    return ((SDL_DisplayMode * const *)list)[index];
}

void * idris_sdl3_closestDisplayMode(uint32_t id, int64_t w, int64_t h, double refresh, uint32_t highDensity)
{
    SDL_DisplayMode mode;
    if (!SDL_GetClosestFullscreenDisplayMode(id, (int)w, (int)h, (float)refresh,
                                             highDensity != 0, &mode)) return NULL;
    SDL_DisplayMode *result = SDL_malloc(sizeof(*result));
    if (result) *result = mode;
    return result;
}

uint32_t idris_sdl3_modeDisplay(void * mode)
{
    return ((const SDL_DisplayMode *)mode)->displayID;
}

uint32_t idris_sdl3_modeFormat(void * mode)
{
    return ((const SDL_DisplayMode *)mode)->format;
}

int64_t idris_sdl3_modeWidth(void * mode)
{
    return ((const SDL_DisplayMode *)mode)->w;
}

int64_t idris_sdl3_modeHeight(void * mode)
{
    return ((const SDL_DisplayMode *)mode)->h;
}

double idris_sdl3_modeDensity(void * mode)
{
    return ((const SDL_DisplayMode *)mode)->pixel_density;
}

double idris_sdl3_modeRefresh(void * mode)
{
    return ((const SDL_DisplayMode *)mode)->refresh_rate;
}

int64_t idris_sdl3_modeRefreshNumerator(void * mode)
{
    return ((const SDL_DisplayMode *)mode)->refresh_rate_numerator;
}

int64_t idris_sdl3_modeRefreshDenominator(void * mode)
{
    return ((const SDL_DisplayMode *)mode)->refresh_rate_denominator;
}

uint64_t idris_sdl3_windowFlag(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_WINDOW_FULLSCREEN;
    case 1: return SDL_WINDOW_OPENGL;
    case 2: return SDL_WINDOW_OCCLUDED;
    case 3: return SDL_WINDOW_HIDDEN;
    case 4: return SDL_WINDOW_BORDERLESS;
    case 5: return SDL_WINDOW_RESIZABLE;
    case 6: return SDL_WINDOW_MINIMIZED;
    case 7: return SDL_WINDOW_MAXIMIZED;
    case 8: return SDL_WINDOW_MOUSE_GRABBED;
    case 9: return SDL_WINDOW_INPUT_FOCUS;
    case 10: return SDL_WINDOW_MOUSE_FOCUS;
    case 11: return SDL_WINDOW_EXTERNAL;
    case 12: return SDL_WINDOW_MODAL;
    case 13: return SDL_WINDOW_HIGH_PIXEL_DENSITY;
    case 14: return SDL_WINDOW_MOUSE_CAPTURE;
    case 15: return SDL_WINDOW_MOUSE_RELATIVE_MODE;
    case 16: return SDL_WINDOW_ALWAYS_ON_TOP;
    case 17: return SDL_WINDOW_UTILITY;
    case 18: return SDL_WINDOW_TOOLTIP;
    case 19: return SDL_WINDOW_POPUP_MENU;
    case 20: return SDL_WINDOW_KEYBOARD_GRABBED;
    case 21: return SDL_WINDOW_FILL_DOCUMENT;
    case 22: return SDL_WINDOW_VULKAN;
    case 23: return SDL_WINDOW_METAL;
    case 24: return SDL_WINDOW_TRANSPARENT;
    case 25: return SDL_WINDOW_NOT_FOCUSABLE;
    default: return 0;
    }
}

void * idris_sdl3_createWindow(const char * title, int64_t w, int64_t h, uint64_t flags)
{
    return SDL_CreateWindow(title, (int)w, (int)h, flags);
}

void idris_sdl3_destroyWindow(void * window)
{
    SDL_DestroyWindow(window);
}

void * idris_sdl3_windowList(void)
{
    return SDL_GetWindows(NULL);
}

uint32_t idris_sdl3_windowListCount(void * list)
{
    SDL_Window * const *windows = list;
    uint32_t count = 0;
    while (windows[count] != NULL) ++count;
    return count;
}

uint32_t idris_sdl3_windowListId(void * list, uint32_t index)
{
    return SDL_GetWindowID(((SDL_Window * const *)list)[index]);
}

uint32_t idris_sdl3_windowId(void * window)
{
    return SDL_GetWindowID(window);
}

uint32_t idris_sdl3_windowDisplay(void * window)
{
    return SDL_GetDisplayForWindow(window);
}

uint64_t idris_sdl3_windowFlags(void * window)
{
    return SDL_GetWindowFlags(window);
}

char * idris_sdl3_windowTitle(void * window)
{
    return copy_string(SDL_GetWindowTitle(window));
}

uint32_t idris_sdl3_setWindowTitle(void * window, const char * title)
{
    return SDL_SetWindowTitle(window, title);
}

void * idris_sdl3_windowSize(void * window)
{
    int x, y;
    if (!SDL_GetWindowSize(window, &x, &y)) return NULL;
    return copy_ints4(x, y, 0, 0);
}

void * idris_sdl3_windowPixelSize(void * window)
{
    int x, y;
    if (!SDL_GetWindowSizeInPixels(window, &x, &y)) return NULL;
    return copy_ints4(x, y, 0, 0);
}

void * idris_sdl3_windowPosition(void * window)
{
    int x, y;
    if (!SDL_GetWindowPosition(window, &x, &y)) return NULL;
    return copy_ints4(x, y, 0, 0);
}

void * idris_sdl3_windowMinimumSize(void * window)
{
    int x, y;
    if (!SDL_GetWindowMinimumSize(window, &x, &y)) return NULL;
    return copy_ints4(x, y, 0, 0);
}

void * idris_sdl3_windowMaximumSize(void * window)
{
    int x, y;
    if (!SDL_GetWindowMaximumSize(window, &x, &y)) return NULL;
    return copy_ints4(x, y, 0, 0);
}

uint32_t idris_sdl3_setWindowSize(void * window, int64_t x, int64_t y)
{
    return SDL_SetWindowSize(window, (int)x, (int)y);
}

uint32_t idris_sdl3_setWindowPosition(void * window, int64_t x, int64_t y)
{
    return SDL_SetWindowPosition(window, (int)x, (int)y);
}

uint32_t idris_sdl3_setWindowMinimumSize(void * window, int64_t x, int64_t y)
{
    return SDL_SetWindowMinimumSize(window, (int)x, (int)y);
}

uint32_t idris_sdl3_setWindowMaximumSize(void * window, int64_t x, int64_t y)
{
    return SDL_SetWindowMaximumSize(window, (int)x, (int)y);
}

uint32_t idris_sdl3_centerWindow(void * window)
{
    return SDL_SetWindowPosition(window, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED);
}

void * idris_sdl3_windowBorders(void * window)
{
    int top, left, bottom, right;
    if (!SDL_GetWindowBordersSize(window, &top, &left, &bottom, &right)) return NULL;
    return copy_ints4(top, left, bottom, right);
}

void * idris_sdl3_windowSafeArea(void * window)
{
    SDL_Rect rect;
    if (!SDL_GetWindowSafeArea(window, &rect)) return NULL;
    return copy_ints4(rect.x, rect.y, rect.w, rect.h);
}

uint32_t idris_sdl3_showWindow(void * window)
{
    return SDL_ShowWindow(window);
}

uint32_t idris_sdl3_hideWindow(void * window)
{
    return SDL_HideWindow(window);
}

uint32_t idris_sdl3_raiseWindow(void * window)
{
    return SDL_RaiseWindow(window);
}

uint32_t idris_sdl3_minimizeWindow(void * window)
{
    return SDL_MinimizeWindow(window);
}

uint32_t idris_sdl3_maximizeWindow(void * window)
{
    return SDL_MaximizeWindow(window);
}

uint32_t idris_sdl3_restoreWindow(void * window)
{
    return SDL_RestoreWindow(window);
}

uint32_t idris_sdl3_syncWindow(void * window)
{
    return SDL_SyncWindow(window);
}

uint32_t idris_sdl3_setWindowFullscreen(void * window, uint32_t enabled)
{
    return SDL_SetWindowFullscreen(window, enabled != 0);
}

uint32_t idris_sdl3_setWindowResizable(void * window, uint32_t enabled)
{
    return SDL_SetWindowResizable(window, enabled != 0);
}

uint32_t idris_sdl3_setWindowBordered(void * window, uint32_t enabled)
{
    return SDL_SetWindowBordered(window, enabled != 0);
}

uint32_t idris_sdl3_setWindowAlwaysOnTop(void * window, uint32_t enabled)
{
    return SDL_SetWindowAlwaysOnTop(window, enabled != 0);
}

uint32_t idris_sdl3_setWindowFocusable(void * window, uint32_t enabled)
{
    return SDL_SetWindowFocusable(window, enabled != 0);
}

uint32_t idris_sdl3_setWindowMouseGrab(void * window, uint32_t enabled)
{
    return SDL_SetWindowMouseGrab(window, enabled != 0);
}

uint32_t idris_sdl3_setWindowKeyboardGrab(void * window, uint32_t enabled)
{
    return SDL_SetWindowKeyboardGrab(window, enabled != 0);
}

uint32_t idris_sdl3_windowMouseGrab(void * window)
{
    return SDL_GetWindowMouseGrab(window);
}

uint32_t idris_sdl3_windowKeyboardGrab(void * window)
{
    return SDL_GetWindowKeyboardGrab(window);
}

double idris_sdl3_windowPixelDensity(void * window)
{
    return SDL_GetWindowPixelDensity(window);
}

double idris_sdl3_windowDisplayScale(void * window)
{
    return SDL_GetWindowDisplayScale(window);
}

double idris_sdl3_windowOpacity(void * window)
{
    return SDL_GetWindowOpacity(window);
}

uint32_t idris_sdl3_setWindowOpacity(void * window, double opacity)
{
    return SDL_SetWindowOpacity(window, (float)opacity);
}

uint32_t idris_sdl3_windowPixelFormat(void * window)
{
    return SDL_GetWindowPixelFormat(window);
}

void * idris_sdl3_windowFullscreenMode(void * window)
{
    return (void *)SDL_GetWindowFullscreenMode(window);
}

uint32_t idris_sdl3_setWindowDesktopMode(void * window)
{
    return SDL_SetWindowFullscreenMode(window, NULL);
}

uint32_t idris_sdl3_setWindowClosestMode(void * window, uint32_t id, int64_t w, int64_t h, double refresh, uint32_t highDensity)
{
    SDL_DisplayMode mode;
    if (!SDL_GetClosestFullscreenDisplayMode(id, (int)w, (int)h, (float)refresh,
                                             highDensity != 0, &mode)) return 0;
    return SDL_SetWindowFullscreenMode(window, &mode);
}

uint32_t idris_sdl3_setWindowAspectRatio(void * window, double minimum, double maximum)
{
    return SDL_SetWindowAspectRatio(window, (float)minimum, (float)maximum);
}

void * idris_sdl3_windowAspectRatio(void * window)
{
    float minimum, maximum;
    if (!SDL_GetWindowAspectRatio(window, &minimum, &maximum)) return NULL;
    double *result = SDL_malloc(2 * sizeof(*result));
    if (result) { result[0] = minimum; result[1] = maximum; }
    return result;
}

double idris_sdl3_snapshotDouble(void * snapshot, uint32_t index)
{
    return ((const double *)snapshot)[index];
}

int64_t idris_sdl3_renderDriverCount(void)
{
    return SDL_GetNumRenderDrivers();
}

char * idris_sdl3_renderDriver(int64_t index)
{
    return copy_string(SDL_GetRenderDriver((int)index));
}

void * idris_sdl3_createRenderer(void * window, uint32_t automatic, const char * name)
{
    SDL_PropertiesID props = SDL_GetWindowProperties(window);
    if (!props) return NULL;
    if (SDL_GetPointerProperty(props, IDRIS_GPU_CLAIM_PROPERTY, NULL)) {
        SDL_SetError("Window already has a managed GPU claim"); return NULL;
    }
    return SDL_CreateRenderer(window, automatic ? NULL : name);
}

void idris_sdl3_destroyRenderer(void * renderer)
{
    SDL_DestroyRenderer(renderer);
}

char * idris_sdl3_rendererName(void * renderer)
{
    return copy_string(SDL_GetRendererName(renderer));
}

void * idris_sdl3_renderOutputSize(void * renderer)
{
    int w, h;
    if (!SDL_GetRenderOutputSize(renderer, &w, &h)) return NULL;
    return copy_ints4(w, h, 0, 0);
}

void * idris_sdl3_currentRenderOutputSize(void * renderer)
{
    int w, h;
    if (!SDL_GetCurrentRenderOutputSize(renderer, &w, &h)) return NULL;
    return copy_ints4(w, h, 0, 0);
}

uint32_t idris_sdl3_renderClear(void * renderer)
{
    return SDL_RenderClear(renderer);
}

uint32_t idris_sdl3_renderPresent(void * renderer)
{
    return SDL_RenderPresent(renderer);
}

uint32_t idris_sdl3_flushRenderer(void * renderer)
{
    return SDL_FlushRenderer(renderer);
}

uint32_t idris_sdl3_setRenderDrawColor(void * renderer, uint8_t r, uint8_t g, uint8_t b, uint8_t a)
{
    return SDL_SetRenderDrawColor(renderer, r, g, b, a);
}

void * idris_sdl3_renderDrawColor(void * renderer)
{
    Uint8 r, g, b, a;
    if (!SDL_GetRenderDrawColor(renderer, &r, &g, &b, &a)) return NULL;
    return copy_ints4(r, g, b, a);
}

uint32_t idris_sdl3_renderPoint(void * renderer, double x, double y)
{
    if (!(valid_float(x) && valid_float(y))) return SDL_SetError("Invalid render coordinates");
    return SDL_RenderPoint(renderer, (float)x, (float)y);
}

uint32_t idris_sdl3_renderLine(void * renderer, double x, double y, double x2, double y2)
{
    if (!(valid_float(x) && valid_float(y) && valid_float(x2) && valid_float(y2))) return SDL_SetError("Invalid render coordinates");
    return SDL_RenderLine(renderer, (float)x, (float)y, (float)x2, (float)y2);
}

uint32_t idris_sdl3_renderRect(void * renderer, uint32_t whole, double x, double y, double w, double h)
{
    if (!whole && !valid_rect(x, y, w, h)) return SDL_SetError("Invalid render rectangle");
    SDL_FRect rect = { whole ? 0 : (float)x, whole ? 0 : (float)y, whole ? 0 : (float)w, whole ? 0 : (float)h };
    return SDL_RenderRect(renderer, whole ? NULL : &rect);
}

uint32_t idris_sdl3_renderFillRect(void * renderer, uint32_t whole, double x, double y, double w, double h)
{
    if (!whole && !valid_rect(x, y, w, h)) return SDL_SetError("Invalid render rectangle");
    SDL_FRect rect = { whole ? 0 : (float)x, whole ? 0 : (float)y, whole ? 0 : (float)w, whole ? 0 : (float)h };
    return SDL_RenderFillRect(renderer, whole ? NULL : &rect);
}

uint32_t idris_sdl3_setRenderViewport(void * renderer, uint32_t reset, int64_t x, int64_t y, int64_t w, int64_t h)
{
    SDL_Rect rect = { (int)x, (int)y, (int)w, (int)h };
    return SDL_SetRenderViewport(renderer, reset ? NULL : &rect);
}

uint32_t idris_sdl3_setRenderClipRect(void * renderer, uint32_t reset, int64_t x, int64_t y, int64_t w, int64_t h)
{
    SDL_Rect rect = { (int)x, (int)y, (int)w, (int)h };
    return SDL_SetRenderClipRect(renderer, reset ? NULL : &rect);
}

void * idris_sdl3_renderViewport(void * renderer)
{
    SDL_Rect rect;
    if (!SDL_GetRenderViewport(renderer, &rect)) return NULL;
    return copy_ints4(rect.x, rect.y, rect.w, rect.h);
}

void * idris_sdl3_renderClipRect(void * renderer)
{
    SDL_Rect rect;
    if (!SDL_GetRenderClipRect(renderer, &rect)) return NULL;
    return copy_ints4(rect.x, rect.y, rect.w, rect.h);
}

void * idris_sdl3_renderSafeArea(void * renderer)
{
    SDL_Rect rect;
    if (!SDL_GetRenderSafeArea(renderer, &rect)) return NULL;
    return copy_ints4(rect.x, rect.y, rect.w, rect.h);
}

uint32_t idris_sdl3_renderClipEnabled(void * renderer)
{
    return SDL_RenderClipEnabled(renderer);
}

uint32_t idris_sdl3_setRenderScale(void * renderer, double x, double y)
{
    if (!valid_float(x) || !valid_float(y) || (float)x <= 0 || (float)y <= 0)
        return SDL_SetError("Invalid render scale");
    return SDL_SetRenderScale(renderer, (float)x, (float)y);
}

void * idris_sdl3_renderScale(void * renderer)
{
    float x, y;
    if (!SDL_GetRenderScale(renderer, &x, &y)) return NULL;
    return copy_doubles2(x, y);
}

void * idris_sdl3_renderCoordinatesFromWindow(void * renderer, double x, double y)
{
    float ox, oy;
    if (!valid_float(x) || !valid_float(y)) { SDL_SetError("Invalid coordinates"); return NULL; }
    if (!SDL_RenderCoordinatesFromWindow(renderer, (float)x, (float)y, &ox, &oy)) return NULL;
    return copy_doubles2(ox, oy);
}

void * idris_sdl3_renderCoordinatesToWindow(void * renderer, double x, double y)
{
    float ox, oy;
    if (!valid_float(x) || !valid_float(y)) { SDL_SetError("Invalid coordinates"); return NULL; }
    if (!SDL_RenderCoordinatesToWindow(renderer, (float)x, (float)y, &ox, &oy)) return NULL;
    return copy_doubles2(ox, oy);
}

uint32_t idris_sdl3_setRenderLogicalPresentation(void * renderer, int64_t w, int64_t h, uint32_t mode)
{
    SDL_RendererLogicalPresentation m;
    switch (mode) {
    case 0: m = SDL_LOGICAL_PRESENTATION_DISABLED; break;
    case 1: m = SDL_LOGICAL_PRESENTATION_STRETCH; break;
    case 2: m = SDL_LOGICAL_PRESENTATION_LETTERBOX; break;
    case 3: m = SDL_LOGICAL_PRESENTATION_OVERSCAN; break;
    case 4: m = SDL_LOGICAL_PRESENTATION_INTEGER_SCALE; break;
    default: return SDL_SetError("Invalid logical presentation");
    }
    return SDL_SetRenderLogicalPresentation(renderer, (int)w, (int)h, m);
}

void * idris_sdl3_renderLogicalPresentation(void * renderer)
{
    int w, h, tag;
    SDL_RendererLogicalPresentation mode;
    if (!SDL_GetRenderLogicalPresentation(renderer, &w, &h, &mode)) return NULL;
    switch (mode) {
    case SDL_LOGICAL_PRESENTATION_DISABLED: tag = 0; break;
    case SDL_LOGICAL_PRESENTATION_STRETCH: tag = 1; break;
    case SDL_LOGICAL_PRESENTATION_LETTERBOX: tag = 2; break;
    case SDL_LOGICAL_PRESENTATION_OVERSCAN: tag = 3; break;
    case SDL_LOGICAL_PRESENTATION_INTEGER_SCALE: tag = 4; break;
    default: tag = -1; break;
    }
    return copy_ints4(w, h, tag, 0);
}

uint32_t idris_sdl3_setRenderVSync(void * renderer, int64_t interval)
{
    return SDL_SetRenderVSync(renderer, (int)interval);
}

void * idris_sdl3_renderVSync(void * renderer)
{
    int interval;
    if (!SDL_GetRenderVSync(renderer, &interval)) return NULL;
    return copy_ints4(interval, 0, 0, 0);
}

uint32_t idris_sdl3_blendMode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_BLENDMODE_NONE;
    case 1: return SDL_BLENDMODE_BLEND;
    case 2: return SDL_BLENDMODE_ADD;
    case 3: return SDL_BLENDMODE_MOD;
    case 4: return SDL_BLENDMODE_MUL;
    case 5: return SDL_BLENDMODE_BLEND_PREMULTIPLIED;
    case 6: return SDL_BLENDMODE_ADD_PREMULTIPLIED;
    default: return SDL_BLENDMODE_INVALID;
    }
}

uint32_t idris_sdl3_setRenderDrawBlendMode(void * renderer, uint32_t mode)
{
    return SDL_SetRenderDrawBlendMode(renderer, mode);
}

void * idris_sdl3_renderDrawBlendMode(void * renderer)
{
    SDL_BlendMode mode;
    if (!SDL_GetRenderDrawBlendMode(renderer, &mode)) return NULL;
    return copy_ints4((int64_t)mode, 0, 0, 0);
}

uint32_t idris_sdl3_setTextureBlendMode(void * texture, uint32_t mode)
{
    return SDL_SetTextureBlendMode(texture, mode);
}

void * idris_sdl3_textureBlendMode(void * texture)
{
    SDL_BlendMode mode;
    if (!SDL_GetTextureBlendMode(texture, &mode)) return NULL;
    return copy_ints4((int64_t)mode, 0, 0, 0);
}

uint32_t idris_sdl3_packedPixelFormat(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_PIXELFORMAT_RGBA32;
    case 1: return SDL_PIXELFORMAT_BGRA32;
    case 2: return SDL_PIXELFORMAT_ARGB32;
    case 3: return SDL_PIXELFORMAT_ABGR32;
    case 4: return SDL_PIXELFORMAT_RGB24;
    case 5: return SDL_PIXELFORMAT_BGR24;
    default: return SDL_PIXELFORMAT_UNKNOWN;
    }
}

void * idris_sdl3_createTexture(void * renderer, uint32_t format, uint32_t access, int64_t w, int64_t h)
{
    SDL_TextureAccess a;
    switch (access) {
    case 0: a = SDL_TEXTUREACCESS_STATIC; break;
    case 1: a = SDL_TEXTUREACCESS_STREAMING; break;
    case 2: a = SDL_TEXTUREACCESS_TARGET; break;
    default: SDL_SetError("Invalid texture access"); return NULL;
    }
    return SDL_CreateTexture(renderer, (SDL_PixelFormat)format, a, (int)w, (int)h);
}

void idris_sdl3_destroyTexture(void * texture)
{
    SDL_DestroyTexture(texture);
}

void * idris_sdl3_textureSize(void * texture)
{
    float w, h;
    if (!SDL_GetTextureSize(texture, &w, &h)) return NULL;
    return copy_doubles2(w, h);
}

uint32_t idris_sdl3_setTextureColorMod(void * texture, uint8_t r, uint8_t g, uint8_t b)
{
    return SDL_SetTextureColorMod(texture, r, g, b);
}

void * idris_sdl3_textureColorMod(void * texture)
{
    Uint8 r, g, b;
    if (!SDL_GetTextureColorMod(texture, &r, &g, &b)) return NULL;
    return copy_ints4(r, g, b, 0);
}

uint32_t idris_sdl3_setTextureAlphaMod(void * texture, uint8_t a)
{
    return SDL_SetTextureAlphaMod(texture, a);
}

void * idris_sdl3_textureAlphaMod(void * texture)
{
    Uint8 alpha;
    if (!SDL_GetTextureAlphaMod(texture, &alpha)) return NULL;
    return copy_ints4(alpha, 0, 0, 0);
}

uint32_t idris_sdl3_setTextureScaleMode(void * texture, uint32_t mode)
{
    switch (mode) {
    case 0: return SDL_SetTextureScaleMode(texture, SDL_SCALEMODE_NEAREST);
    case 1: return SDL_SetTextureScaleMode(texture, SDL_SCALEMODE_LINEAR);
    default: return SDL_SetError("Invalid texture scale mode");
    }
}

void * idris_sdl3_textureScaleMode(void * texture)
{
    SDL_ScaleMode mode;
    if (!SDL_GetTextureScaleMode(texture, &mode)) return NULL;
    int tag = mode == SDL_SCALEMODE_NEAREST ? 0 : mode == SDL_SCALEMODE_LINEAR ? 1 : -1;
    return copy_ints4(tag, 0, 0, 0);
}

uint32_t idris_sdl3_uploadTexture(void * texture, int64_t x, int64_t y, int64_t w, int64_t h, void * pixels, uint64_t length, int64_t pitch, uint32_t locked)
{
    SDL_Texture *t = texture;
    if (!t) return SDL_SetError("Invalid texture");
    unsigned bpp;
    switch (t->format) {
    case SDL_PIXELFORMAT_RGBA32: case SDL_PIXELFORMAT_BGRA32:
    case SDL_PIXELFORMAT_ARGB32: case SDL_PIXELFORMAT_ABGR32: bpp = 4; break;
    case SDL_PIXELFORMAT_RGB24: case SDL_PIXELFORMAT_BGR24: bpp = 3; break;
    default: return SDL_SetError("Unsupported packed texture format");
    }
    if (!pixels || x < 0 || y < 0 || w <= 0 || h <= 0 ||
        x > t->w || y > t->h || w > t->w - x || h > t->h - y ||
        pitch <= 0 || pitch > INT_MAX || length > SIZE_MAX)
        return SDL_SetError("Invalid texture upload bounds");
    uint64_t row = (uint64_t)w * bpp;
    if (row > (uint64_t)pitch ||
        (uint64_t)h * (uint64_t)pitch > length)
        return SDL_SetError("Texture upload buffer too small");
    SDL_Rect rect = { (int)x, (int)y, (int)w, (int)h };
    if (!locked) return SDL_UpdateTexture(t, &rect, pixels, (int)pitch);
    void *dest;
    int dest_pitch;
    if (!SDL_LockTexture(t, &rect, &dest, &dest_pitch)) return 0;
    if (dest_pitch <= 0 || (uint64_t)dest_pitch < row ||
        (uint64_t)(h - 1) * (uint64_t)dest_pitch + row > SIZE_MAX) {
        SDL_UnlockTexture(t);
        return SDL_SetError("Invalid locked texture pitch");
    }
    for (int64_t i = 0; i < h; ++i)
        SDL_memcpy((uint8_t *)dest + (size_t)i * (size_t)dest_pitch,
                   (const uint8_t *)pixels + (size_t)i * (size_t)pitch, (size_t)row);
    SDL_UnlockTexture(t);
    return 1;
}

uint32_t idris_sdl3_textureBelongsTo(void * renderer, void * texture)
{
    return SDL_GetRendererFromTexture(texture) == renderer;
}

void * idris_sdl3_renderTarget(void * renderer)
{
    return SDL_GetRenderTarget(renderer);
}

uint32_t idris_sdl3_setRenderTarget(void * renderer, void * texture)
{
    return SDL_SetRenderTarget(renderer, texture);
}

uint32_t idris_sdl3_setWindowRenderTarget(void * renderer)
{
    return SDL_SetRenderTarget(renderer, NULL);
}

uint32_t idris_sdl3_renderTexture(void * renderer, void * texture, uint32_t allSource, double sx, double sy, double sw, double sh, uint32_t allDest, double dx, double dy, double dw, double dh)
{
    if (SDL_GetRenderTarget(renderer) == texture) return SDL_SetError("Cannot sample the active render target");
    if (!allSource && !valid_rect(sx, sy, sw, sh)) return SDL_SetError("Invalid source rectangle");
    if (!allDest && !valid_rect(dx, dy, dw, dh)) return SDL_SetError("Invalid destination rectangle");
    SDL_FRect src = { allSource ? 0 : (float)sx, allSource ? 0 : (float)sy,
                      allSource ? 0 : (float)sw, allSource ? 0 : (float)sh };
    SDL_FRect dst = { allDest ? 0 : (float)dx, allDest ? 0 : (float)dy,
                      allDest ? 0 : (float)dw, allDest ? 0 : (float)dh };
    return SDL_RenderTexture(renderer, texture, allSource ? NULL : &src, allDest ? NULL : &dst);
}

uint32_t idris_sdl3_renderTextureRotated(void * renderer, void * texture, uint32_t allSource, double sx, double sy, double sw, double sh, uint32_t allDest, double dx, double dy, double dw, double dh, double angle, uint32_t defaultCenter, double cx, double cy, uint32_t flip)
{
    if (SDL_GetRenderTarget(renderer) == texture) return SDL_SetError("Cannot sample the active render target");
    if (!allSource && !valid_rect(sx, sy, sw, sh)) return SDL_SetError("Invalid source rectangle");
    if (!allDest && !valid_rect(dx, dy, dw, dh)) return SDL_SetError("Invalid destination rectangle");
    SDL_FRect src = { allSource ? 0 : (float)sx, allSource ? 0 : (float)sy,
                      allSource ? 0 : (float)sw, allSource ? 0 : (float)sh };
    SDL_FRect dst = { allDest ? 0 : (float)dx, allDest ? 0 : (float)dy,
                      allDest ? 0 : (float)dw, allDest ? 0 : (float)dh };
    if (!valid_float(angle) || (!defaultCenter && (!valid_float(cx) || !valid_float(cy))))
        return SDL_SetError("Invalid texture transform");
    SDL_FPoint center = { defaultCenter ? 0 : (float)cx, defaultCenter ? 0 : (float)cy };
    SDL_FlipMode mode;
    switch (flip) {
    case 0: mode = SDL_FLIP_NONE; break;
    case 1: mode = SDL_FLIP_HORIZONTAL; break;
    case 2: mode = SDL_FLIP_VERTICAL; break;
    case 3: mode = (SDL_FlipMode)(SDL_FLIP_HORIZONTAL | SDL_FLIP_VERTICAL); break;
    default: return SDL_SetError("Invalid flip mode");
    }
    return SDL_RenderTextureRotated(renderer, texture, allSource ? NULL : &src,
                                    allDest ? NULL : &dst, angle, defaultCenter ? NULL : &center, mode);
}

void * idris_sdl3_readRenderPixel(void * renderer, int64_t x, int64_t y)
{
    SDL_Rect rect = { (int)x, (int)y, 1, 1 };
    SDL_Surface *surface = SDL_RenderReadPixels(renderer, &rect);
    if (!surface) return NULL;
    Uint8 r, g, b, a;
    bool ok = SDL_ReadSurfacePixel(surface, 0, 0, &r, &g, &b, &a);
    if (!ok) {
        char *error = copy_string(SDL_GetError());
        SDL_DestroySurface(surface);
        if (error) { SDL_SetError("%s", error); SDL_free(error); }
        return NULL;
    }
    SDL_DestroySurface(surface);
    return copy_ints4(r, g, b, a);
}

void * idris_sdl3_allocateVertices(uint64_t count)
{
    if (!count || count > INT_MAX || count > SIZE_MAX / sizeof(SDL_Vertex)) {
        SDL_SetError("Invalid geometry vertex count"); return NULL;
    }
    return SDL_calloc((size_t)count, sizeof(SDL_Vertex));
}

uint32_t idris_sdl3_setVertex(void * vertices, uint32_t index, double x, double y, uint8_t r, uint8_t g, uint8_t b, uint8_t a, double u, double v)
{
    if (!valid_float(x) || !valid_float(y) || !valid_float(u) || !valid_float(v))
        return SDL_SetError("Invalid vertex coordinates");
    SDL_Vertex vertex = {
        { (float)x, (float)y },
        { r / 255.0f, g / 255.0f, b / 255.0f, a / 255.0f },
        { (float)u, (float)v }
    };
    ((SDL_Vertex *)vertices)[index] = vertex;
    return 1;
}

uint32_t idris_sdl3_renderGeometry(void * renderer, void * vertices, int64_t count)
{
    return SDL_RenderGeometry(renderer, NULL, vertices, (int)count, NULL, 0);
}

uint32_t idris_sdl3_renderTexturedGeometry(void * renderer, void * texture, void * vertices, int64_t count)
{
    if (SDL_GetRenderTarget(renderer) == texture) return SDL_SetError("Cannot sample the active render target");
    return SDL_RenderGeometry(renderer, texture, vertices, (int)count, NULL, 0);
}

void * idris_sdl3_allocatePoints(uint64_t count)
{
    if (!count || count > INT_MAX || count > SIZE_MAX / sizeof(SDL_FPoint)) {
        SDL_SetError("Invalid rendering array count"); return NULL;
    }
    return SDL_calloc((size_t)count, sizeof(SDL_FPoint));
}

uint32_t idris_sdl3_writePoint(void * array, uint32_t index, double x, double y)
{
    if (!(valid_float(x) && valid_float(y))) return SDL_SetError("Invalid rendering coordinates");
    SDL_FPoint value = { (float)x, (float)y };
    ((SDL_FPoint *)array)[index] = value;
    return 1;
}

void * idris_sdl3_allocateRects(uint64_t count)
{
    if (!count || count > INT_MAX || count > SIZE_MAX / sizeof(SDL_FRect)) {
        SDL_SetError("Invalid rendering array count"); return NULL;
    }
    return SDL_calloc((size_t)count, sizeof(SDL_FRect));
}

uint32_t idris_sdl3_writeRect(void * array, uint32_t index, double x, double y, double w, double h)
{
    if (!(valid_rect(x, y, w, h))) return SDL_SetError("Invalid rendering coordinates");
    SDL_FRect value = { (float)x, (float)y, (float)w, (float)h };
    ((SDL_FRect *)array)[index] = value;
    return 1;
}

uint32_t idris_sdl3_renderPoints(void * renderer, void * array, int64_t count)
{
    return SDL_RenderPoints(renderer, array, (int)count);
}

uint32_t idris_sdl3_renderLines(void * renderer, void * array, int64_t count)
{
    return SDL_RenderLines(renderer, array, (int)count);
}

uint32_t idris_sdl3_renderRects(void * renderer, void * array, int64_t count)
{
    return SDL_RenderRects(renderer, array, (int)count);
}

uint32_t idris_sdl3_renderFillRects(void * renderer, void * array, int64_t count)
{
    return SDL_RenderFillRects(renderer, array, (int)count);
}

uint32_t idris_sdl3_surfaceFormat(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_PIXELFORMAT_INDEX1LSB;
    case 1: return SDL_PIXELFORMAT_INDEX1MSB;
    case 2: return SDL_PIXELFORMAT_INDEX2LSB;
    case 3: return SDL_PIXELFORMAT_INDEX2MSB;
    case 4: return SDL_PIXELFORMAT_INDEX4LSB;
    case 5: return SDL_PIXELFORMAT_INDEX4MSB;
    case 6: return SDL_PIXELFORMAT_INDEX8;
    case 7: return SDL_PIXELFORMAT_RGB332;
    case 8: return SDL_PIXELFORMAT_RGB565;
    case 9: return SDL_PIXELFORMAT_BGR565;
    case 10: return SDL_PIXELFORMAT_XRGB1555;
    case 11: return SDL_PIXELFORMAT_ARGB1555;
    case 12: return SDL_PIXELFORMAT_RGBA5551;
    case 13: return SDL_PIXELFORMAT_ARGB4444;
    case 14: return SDL_PIXELFORMAT_RGBA4444;
    case 15: return SDL_PIXELFORMAT_XRGB8888;
    case 16: return SDL_PIXELFORMAT_XBGR8888;
    case 17: return SDL_PIXELFORMAT_RGBX8888;
    case 18: return SDL_PIXELFORMAT_BGRX8888;
    case 19: return SDL_PIXELFORMAT_ARGB8888;
    case 20: return SDL_PIXELFORMAT_RGBA8888;
    case 21: return SDL_PIXELFORMAT_ABGR8888;
    case 22: return SDL_PIXELFORMAT_BGRA8888;
    case 23: return SDL_PIXELFORMAT_ARGB2101010;
    case 24: return SDL_PIXELFORMAT_RGBA64;
    case 25: return SDL_PIXELFORMAT_RGBA64_FLOAT;
    case 26: return SDL_PIXELFORMAT_RGBA128_FLOAT;
    case 27: return SDL_PIXELFORMAT_YV12;
    case 28: return SDL_PIXELFORMAT_IYUV;
    case 29: return SDL_PIXELFORMAT_YUY2;
    case 30: return SDL_PIXELFORMAT_UYVY;
    case 31: return SDL_PIXELFORMAT_YVYU;
    case 32: return SDL_PIXELFORMAT_NV12;
    case 33: return SDL_PIXELFORMAT_NV21;
    case 34: return SDL_PIXELFORMAT_P010;
    default: return SDL_PIXELFORMAT_UNKNOWN;
    }
}

char * idris_sdl3_pixelFormatName(uint32_t format)
{
    return copy_string(SDL_GetPixelFormatName((SDL_PixelFormat)format));
}

void * idris_sdl3_pixelFormatInfo(uint32_t format)
{
    const SDL_PixelFormatDetails *d = SDL_GetPixelFormatDetails((SDL_PixelFormat)format);
    if (!d) return NULL;
    int64_t *v = SDL_malloc(9 * sizeof(*v));
    if (v) {
        v[0] = d->bits_per_pixel; v[1] = d->bytes_per_pixel;
        v[2] = d->Rmask; v[3] = d->Gmask; v[4] = d->Bmask; v[5] = d->Amask;
        v[6] = SDL_ISPIXELFORMAT_INDEXED(format) != 0;
        v[7] = SDL_ISPIXELFORMAT_FOURCC(format) != 0;
        v[8] = SDL_ISPIXELFORMAT_ALPHA(format) != 0;
    }
    return v;
}

void * idris_sdl3_mapPixelRGBA(uint32_t format, uint8_t r, uint8_t g, uint8_t b, uint8_t a)
{
    const SDL_PixelFormatDetails *d = SDL_GetPixelFormatDetails((SDL_PixelFormat)format);
    if (!d) return NULL;
    if (SDL_ISPIXELFORMAT_INDEXED(format) || SDL_ISPIXELFORMAT_FOURCC(format) ||
        d->bytes_per_pixel > 4 || d->bits_per_pixel > 32 || !d->bytes_per_pixel) {
        SDL_SetError("Format requires palette or non-32-bit pixel access"); return NULL;
    }
    return copy_ints4(SDL_MapRGBA(d, NULL, r, g, b, a), 0, 0, 0);
}

void * idris_sdl3_unmapPixelRGBA(uint32_t format, uint32_t pixel)
{
    const SDL_PixelFormatDetails *d = SDL_GetPixelFormatDetails((SDL_PixelFormat)format);
    if (!d) return NULL;
    if (SDL_ISPIXELFORMAT_INDEXED(format) || SDL_ISPIXELFORMAT_FOURCC(format) ||
        d->bytes_per_pixel > 4 || d->bits_per_pixel > 32 || !d->bytes_per_pixel) {
        SDL_SetError("Format requires palette or non-32-bit pixel access"); return NULL;
    }
    Uint8 r, g, b, a;
    SDL_GetRGBA(pixel, d, NULL, &r, &g, &b, &a);
    return copy_ints4(r, g, b, a);
}

void * idris_sdl3_createSurface(int64_t w, int64_t h, uint32_t format)
{
    return SDL_CreateSurface((int)w, (int)h, (SDL_PixelFormat)format);
}

void idris_sdl3_destroySurface(void * surface)
{
    SDL_DestroySurface(surface);
}

void * idris_sdl3_surfaceInfo(void * surface)
{
    SDL_Surface *s = surface;
    return copy_ints4(s->w, s->h, s->pitch, s->format);
}

void * idris_sdl3_duplicateSurface(void * surface)
{
    return SDL_DuplicateSurface(surface);
}

void * idris_sdl3_convertSurface(void * surface, uint32_t format)
{
    return SDL_ConvertSurface(surface, (SDL_PixelFormat)format);
}

void * idris_sdl3_scaleSurface(void * surface, int64_t w, int64_t h, uint32_t mode)
{
    return SDL_ScaleSurface(surface, (int)w, (int)h, mode ? SDL_SCALEMODE_LINEAR : SDL_SCALEMODE_NEAREST);
}

void * idris_sdl3_loadSurfaceBMP(const char * path)
{
    return SDL_LoadBMP(path);
}

uint32_t idris_sdl3_saveSurfaceBMP(void * surface, const char * path)
{
    return SDL_SaveBMP(surface, path);
}

void * idris_sdl3_readSurfacePixel(void * surface, int64_t x, int64_t y)
{
    SDL_Surface *s = surface;
    if (x < 0 || y < 0 || x >= s->w || y >= s->h) { SDL_SetError("Surface pixel out of bounds"); return NULL; }
    Uint8 r, g, b, a;
    if (!SDL_ReadSurfacePixel(s, (int)x, (int)y, &r, &g, &b, &a)) return NULL;
    return copy_ints4(r, g, b, a);
}

uint32_t idris_sdl3_writeSurfacePixel(void * surface, int64_t x, int64_t y, uint8_t r, uint8_t g, uint8_t b, uint8_t a)
{
    SDL_Surface *s = surface;
    if (x < 0 || y < 0 || x >= s->w || y >= s->h) return SDL_SetError("Surface pixel out of bounds");
    return SDL_WriteSurfacePixel(s, (int)x, (int)y, r, g, b, a);
}

void * idris_sdl3_mapSurfaceRGBA(void * surface, uint8_t r, uint8_t g, uint8_t b, uint8_t a)
{
    SDL_Surface *s = surface;
    const SDL_PixelFormatDetails *d = SDL_GetPixelFormatDetails(s->format);
    if (!d) return NULL;
    SDL_Palette *palette = SDL_GetSurfacePalette(s);
    if (SDL_ISPIXELFORMAT_FOURCC(s->format) || d->bytes_per_pixel > 4 || d->bits_per_pixel > 32 ||
        (SDL_ISPIXELFORMAT_INDEXED(s->format) && !palette)) {
        SDL_SetError("Surface has no compatible packed pixel mapping"); return NULL;
    }
    return copy_ints4(SDL_MapRGBA(d, palette, r, g, b, a), 0, 0, 0);
}

uint32_t idris_sdl3_fillSurfaceRect(void * surface, uint32_t whole, int64_t x, int64_t y, int64_t w, int64_t h, uint32_t pixel)
{
    SDL_Rect rect = { (int)x, (int)y, (int)w, (int)h };
    return SDL_FillSurfaceRect(surface, whole ? NULL : &rect, pixel);
}

void * idris_sdl3_surfaceClipRect(void * surface)
{
    SDL_Rect rect;
    if (!SDL_GetSurfaceClipRect(surface, &rect)) return NULL;
    return copy_ints4(rect.x, rect.y, rect.w, rect.h);
}

uint32_t idris_sdl3_setSurfaceClipRect(void * surface, uint32_t whole, int64_t x, int64_t y, int64_t w, int64_t h)
{
    SDL_Rect rect = { (int)x, (int)y, (int)w, (int)h };
    return SDL_SetSurfaceClipRect(surface, whole ? NULL : &rect);
}

uint32_t idris_sdl3_blitSurface(void * src, void * dst, uint32_t wholeSrc, int64_t sx, int64_t sy, int64_t sw, int64_t sh, int64_t dx, int64_t dy)
{
    if (src == dst) return SDL_SetError("Self blits are not supported by this managed API");
    SDL_Rect sr = { (int)sx, (int)sy, (int)sw, (int)sh };
    SDL_Rect dr = { (int)dx, (int)dy, 0, 0 };
    return SDL_BlitSurface(src, wholeSrc ? NULL : &sr, dst, &dr);
}

uint32_t idris_sdl3_blitSurfaceScaled(void * src, void * dst, uint32_t wholeSrc, int64_t sx, int64_t sy, int64_t sw, int64_t sh, uint32_t wholeDst, int64_t dx, int64_t dy, int64_t dw, int64_t dh, uint32_t mode)
{
    if (src == dst) return SDL_SetError("Self blits are not supported by this managed API");
    SDL_Rect sr = { (int)sx, (int)sy, (int)sw, (int)sh };
    SDL_Rect dr = { (int)dx, (int)dy, (int)dw, (int)dh };
    return SDL_BlitSurfaceScaled(src, wholeSrc ? NULL : &sr, dst, wholeDst ? NULL : &dr,
                                 mode ? SDL_SCALEMODE_LINEAR : SDL_SCALEMODE_NEAREST);
}

uint32_t idris_sdl3_flipSurface(void * surface, uint32_t mode)
{
    SDL_FlipMode flip;
    switch (mode) {
    case 0: flip = SDL_FLIP_NONE; break;
    case 1: flip = SDL_FLIP_HORIZONTAL; break;
    case 2: flip = SDL_FLIP_VERTICAL; break;
    case 3: return SDL_FlipSurface(surface, SDL_FLIP_HORIZONTAL) && SDL_FlipSurface(surface, SDL_FLIP_VERTICAL);
    default: return SDL_SetError("Invalid flip");
    }
    return SDL_FlipSurface(surface, flip);
}

uint32_t idris_sdl3_setSurfaceRLE(void * surface, uint32_t enabled)
{
    return SDL_SetSurfaceRLE(surface, enabled != 0);
}

uint32_t idris_sdl3_surfaceHasRLE(void * surface)
{
    return SDL_SurfaceHasRLE(surface);
}

uint32_t idris_sdl3_setSurfaceBlendMode(void * surface, uint32_t mode)
{
    return SDL_SetSurfaceBlendMode(surface, (SDL_BlendMode)mode);
}

void * idris_sdl3_surfaceBlendMode(void * surface)
{
    SDL_BlendMode mode;
    if (!SDL_GetSurfaceBlendMode(surface, &mode)) return NULL;
    return copy_ints4((int64_t)mode, 0, 0, 0);
}

uint32_t idris_sdl3_setSurfaceColorMod(void * surface, uint8_t r, uint8_t g, uint8_t b)
{
    return SDL_SetSurfaceColorMod(surface, r, g, b);
}

void * idris_sdl3_surfaceColorMod(void * surface)
{
    Uint8 r, g, b;
    if (!SDL_GetSurfaceColorMod(surface, &r, &g, &b)) return NULL;
    return copy_ints4(r, g, b, 255);
}

uint32_t idris_sdl3_setSurfaceAlphaMod(void * surface, uint8_t a)
{
    return SDL_SetSurfaceAlphaMod(surface, a);
}

void * idris_sdl3_surfaceAlphaMod(void * surface)
{
    Uint8 a;
    if (!SDL_GetSurfaceAlphaMod(surface, &a)) return NULL;
    return copy_ints4(a, 0, 0, 0);
}

uint32_t idris_sdl3_setSurfaceColorKey(void * surface, uint32_t enabled, uint32_t key)
{
    return SDL_SetSurfaceColorKey(surface, enabled != 0, key);
}

void * idris_sdl3_surfaceColorKey(void * surface)
{
    Uint32 key;
    if (!SDL_SurfaceHasColorKey(surface)) return copy_ints4(0, 0, 0, 0);
    if (!SDL_GetSurfaceColorKey(surface, &key)) return NULL;
    return copy_ints4(1, key, 0, 0);
}

uint32_t idris_sdl3_surfaceColorspace(void * surface)
{
    return SDL_GetSurfaceColorspace(surface);
}

uint32_t idris_sdl3_setSurfaceColorspace(void * surface, uint32_t colorspace)
{
    return SDL_SetSurfaceColorspace(surface, (SDL_Colorspace)colorspace);
}

void * idris_sdl3_createPalette(int64_t count)
{
    return SDL_CreatePalette((int)count);
}

void idris_sdl3_destroyPalette(void * palette)
{
    SDL_DestroyPalette(palette);
}

int64_t idris_sdl3_paletteCount(void * palette)
{
    return ((SDL_Palette *)palette)->ncolors;
}

void * idris_sdl3_paletteColor(void * palette, int64_t index)
{
    SDL_Palette *p = palette;
    if (index < 0 || index >= p->ncolors) { SDL_SetError("Palette index out of bounds"); return NULL; }
    SDL_Color c = p->colors[index];
    return copy_ints4(c.r, c.g, c.b, c.a);
}

uint32_t idris_sdl3_setPaletteColor(void * palette, int64_t index, uint8_t r, uint8_t g, uint8_t b, uint8_t a)
{
    SDL_Palette *p = palette;
    if (index < 0 || index >= p->ncolors) return SDL_SetError("Palette index out of bounds");
    SDL_Color color = { r, g, b, a };
    return SDL_SetPaletteColors(p, &color, (int)index, 1);
}

uint32_t idris_sdl3_setSurfacePalette(void * surface, void * palette)
{
    SDL_Surface *s = surface;
    SDL_Palette *p = palette;
    const SDL_PixelFormatDetails *d = SDL_GetPixelFormatDetails(s->format);
    if (!d) return 0;
    if (!SDL_ISPIXELFORMAT_INDEXED(s->format) || d->bits_per_pixel > 8 ||
        d->bits_per_pixel == 0 || p->ncolors != (1 << d->bits_per_pixel))
        return SDL_SetError("Palette must cover all indices in the surface format");
    return SDL_SetSurfacePalette(s, p);
}

int64_t idris_sdl3_surfacePaletteCount(void * surface)
{
    SDL_Palette *p = SDL_GetSurfacePalette(surface);
    return p ? p->ncolors : 0;
}

void * idris_sdl3_surfacePaletteColor(void * surface, int64_t index)
{
    SDL_Palette *p = SDL_GetSurfacePalette(surface);
    if (!p || index < 0 || index >= p->ncolors) { SDL_SetError("Palette index out of bounds"); return NULL; }
    SDL_Color c = p->colors[index];
    return copy_ints4(c.r, c.g, c.b, c.a);
}

uint32_t idris_sdl3_surfaceCopyRows(void * surface, void * bytes, uint64_t length, int64_t pitch, uint32_t upload)
{
    SDL_Surface *s = surface;
    const SDL_PixelFormatDetails *d = SDL_GetPixelFormatDetails(s->format);
    if (!d) return 0;
    if (SDL_ISPIXELFORMAT_FOURCC(s->format) || d->bits_per_pixel < 8 ||
        !d->bytes_per_pixel || s->w <= 0 || s->h <= 0 || pitch <= 0 || pitch > INT_MAX ||
        length > SIZE_MAX || !bytes) return SDL_SetError("Unsupported surface layout or pitch");
    uint64_t row = (uint64_t)s->w * d->bytes_per_pixel;
    if (row > (uint64_t)pitch || (uint64_t)s->h * (uint64_t)pitch > length)
        return SDL_SetError("Surface buffer too small");
    if (!SDL_LockSurface(s)) return 0;
    if (!s->pixels || s->pitch <= 0 || row > (uint64_t)s->pitch ||
        (uint64_t)s->h * (uint64_t)s->pitch > SIZE_MAX) {
        SDL_UnlockSurface(s);
        return SDL_SetError("Invalid native surface layout");
    }
    for (int y = 0; y < s->h; ++y) {
        uint8_t *surface_row = (uint8_t *)s->pixels + (size_t)y * (size_t)s->pitch;
        uint8_t *buffer_row = (uint8_t *)bytes + (size_t)y * (size_t)pitch;
        if (upload) SDL_memcpy(surface_row, buffer_row, (size_t)row);
        else SDL_memcpy(buffer_row, surface_row, (size_t)row);
    }
    SDL_UnlockSurface(s);
    return 1;
}

void * idris_sdl3_createTextureFromSurface(void * renderer, void * surface)
{
    return SDL_CreateTextureFromSurface(renderer, surface);
}

void * idris_sdl3_renderReadSurface(void * renderer, uint32_t whole, int64_t x, int64_t y, int64_t w, int64_t h)
{
    SDL_Rect rect = { (int)x, (int)y, (int)w, (int)h };
    return SDL_RenderReadPixels(renderer, whole ? NULL : &rect);
}

uint32_t idris_sdl3_convertPixelBuffer(int64_t w, int64_t h, uint32_t srcFormat, void * src, uint64_t srcLength, int64_t srcPitch, uint32_t dstFormat, void * dst, uint64_t dstLength, int64_t dstPitch)
{
    const SDL_PixelFormatDetails *s = SDL_GetPixelFormatDetails((SDL_PixelFormat)srcFormat);
    if (!s) return 0;
    const SDL_PixelFormatDetails *d = SDL_GetPixelFormatDetails((SDL_PixelFormat)dstFormat);
    if (!d) return 0;
    if (SDL_ISPIXELFORMAT_FOURCC(srcFormat) || SDL_ISPIXELFORMAT_FOURCC(dstFormat) ||
        SDL_ISPIXELFORMAT_INDEXED(srcFormat) || SDL_ISPIXELFORMAT_INDEXED(dstFormat) ||
        !s->bytes_per_pixel || !d->bytes_per_pixel ||
        s->bytes_per_pixel > 4 || d->bytes_per_pixel > 4)
        return SDL_SetError("Conversion requires packed non-indexed formats up to 32 bits");
    if (!src || !dst || src == dst || w <= 0 || h <= 0 || w > INT_MAX || h > INT_MAX ||
        srcPitch <= 0 || dstPitch <= 0 || srcPitch > INT_MAX || dstPitch > INT_MAX ||
        srcLength > SIZE_MAX || dstLength > SIZE_MAX ||
        (uint64_t)w * s->bytes_per_pixel > (uint64_t)srcPitch ||
        (uint64_t)w * d->bytes_per_pixel > (uint64_t)dstPitch ||
        (uint64_t)h * (uint64_t)srcPitch > srcLength ||
        (uint64_t)h * (uint64_t)dstPitch > dstLength ||
        (s->bytes_per_pixel == 2 && srcPitch % 2) || (s->bytes_per_pixel == 4 && srcPitch % 4) ||
        (d->bytes_per_pixel == 2 && dstPitch % 2) || (d->bytes_per_pixel == 4 && dstPitch % 4))
        return SDL_SetError("Invalid pixel conversion buffer or pitch");
    return SDL_ConvertPixels((int)w, (int)h, (SDL_PixelFormat)srcFormat, src, (int)srcPitch,
                             (SDL_PixelFormat)dstFormat, dst, (int)dstPitch);
}

uint32_t idris_sdl3_premultiplySurfaceAlpha(void * surface, uint32_t linear)
{
    return SDL_PremultiplySurfaceAlpha(surface, linear != 0);
}

void * idris_sdl3_convertSurfaceColorspace(void * surface, uint32_t format, uint32_t colorspace)
{
    return SDL_ConvertSurfaceAndColorspace(surface, (SDL_PixelFormat)format, NULL, (SDL_Colorspace)colorspace, 0);
}

uint32_t idris_sdl3_texturePixelFormat(void * texture)
{
    return (uint32_t)((SDL_Texture *)texture)->format;
}

uint32_t idris_sdl3_namedColorspace(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_COLORSPACE_SRGB;
    case 1: return SDL_COLORSPACE_SRGB_LINEAR;
    case 2: return SDL_COLORSPACE_HDR10;
    case 3: return SDL_COLORSPACE_JPEG;
    case 4: return SDL_COLORSPACE_BT601_LIMITED;
    case 5: return SDL_COLORSPACE_BT601_FULL;
    case 6: return SDL_COLORSPACE_BT709_LIMITED;
    case 7: return SDL_COLORSPACE_BT709_FULL;
    case 8: return SDL_COLORSPACE_BT2020_LIMITED;
    case 9: return SDL_COLORSPACE_BT2020_FULL;
    default: return SDL_COLORSPACE_UNKNOWN;
    }
}

uint32_t idris_sdl3_eventKindCode(uint32_t tag)
{
    switch (tag) {
    case 2: return SDL_EVENT_QUIT;
    case 3: return SDL_EVENT_TERMINATING;
    case 4: return SDL_EVENT_LOW_MEMORY;
    case 5: return SDL_EVENT_WILL_ENTER_BACKGROUND;
    case 6: return SDL_EVENT_DID_ENTER_BACKGROUND;
    case 7: return SDL_EVENT_WILL_ENTER_FOREGROUND;
    case 8: return SDL_EVENT_DID_ENTER_FOREGROUND;
    case 9: return SDL_EVENT_LOCALE_CHANGED;
    case 10: return SDL_EVENT_SYSTEM_THEME_CHANGED;
    case 11: return SDL_EVENT_KEYMAP_CHANGED;
    case 12: return SDL_EVENT_DISPLAY_ORIENTATION;
    case 13: return SDL_EVENT_DISPLAY_ADDED;
    case 14: return SDL_EVENT_DISPLAY_REMOVED;
    case 15: return SDL_EVENT_DISPLAY_MOVED;
    case 16: return SDL_EVENT_DISPLAY_DESKTOP_MODE_CHANGED;
    case 17: return SDL_EVENT_DISPLAY_CURRENT_MODE_CHANGED;
    case 18: return SDL_EVENT_DISPLAY_CONTENT_SCALE_CHANGED;
    case 19: return SDL_EVENT_DISPLAY_USABLE_BOUNDS_CHANGED;
    case 20: return SDL_EVENT_WINDOW_SHOWN;
    case 21: return SDL_EVENT_WINDOW_HIDDEN;
    case 22: return SDL_EVENT_WINDOW_EXPOSED;
    case 23: return SDL_EVENT_WINDOW_MOVED;
    case 24: return SDL_EVENT_WINDOW_RESIZED;
    case 25: return SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED;
    case 26: return SDL_EVENT_WINDOW_METAL_VIEW_RESIZED;
    case 27: return SDL_EVENT_WINDOW_MINIMIZED;
    case 28: return SDL_EVENT_WINDOW_MAXIMIZED;
    case 29: return SDL_EVENT_WINDOW_RESTORED;
    case 30: return SDL_EVENT_WINDOW_MOUSE_ENTER;
    case 31: return SDL_EVENT_WINDOW_MOUSE_LEAVE;
    case 32: return SDL_EVENT_WINDOW_FOCUS_GAINED;
    case 33: return SDL_EVENT_WINDOW_FOCUS_LOST;
    case 34: return SDL_EVENT_WINDOW_CLOSE_REQUESTED;
    case 35: return SDL_EVENT_WINDOW_HIT_TEST;
    case 36: return SDL_EVENT_WINDOW_ICCPROF_CHANGED;
    case 37: return SDL_EVENT_WINDOW_DISPLAY_CHANGED;
    case 38: return SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED;
    case 39: return SDL_EVENT_WINDOW_SAFE_AREA_CHANGED;
    case 40: return SDL_EVENT_WINDOW_OCCLUDED;
    case 41: return SDL_EVENT_WINDOW_ENTER_FULLSCREEN;
    case 42: return SDL_EVENT_WINDOW_LEAVE_FULLSCREEN;
    case 43: return SDL_EVENT_WINDOW_DESTROYED;
    case 44: return SDL_EVENT_WINDOW_HDR_STATE_CHANGED;
    case 45: return SDL_EVENT_KEY_DOWN;
    case 46: return SDL_EVENT_KEY_UP;
    case 47: return SDL_EVENT_TEXT_INPUT;
    case 48: return SDL_EVENT_TEXT_EDITING;
    case 49: return SDL_EVENT_TEXT_EDITING_CANDIDATES;
    case 50: return SDL_EVENT_MOUSE_MOTION;
    case 51: return SDL_EVENT_MOUSE_BUTTON_DOWN;
    case 52: return SDL_EVENT_MOUSE_BUTTON_UP;
    case 53: return SDL_EVENT_MOUSE_WHEEL;
    case 54: return SDL_EVENT_KEYBOARD_ADDED;
    case 55: return SDL_EVENT_KEYBOARD_REMOVED;
    case 56: return SDL_EVENT_MOUSE_ADDED;
    case 57: return SDL_EVENT_MOUSE_REMOVED;
    case 58: return SDL_EVENT_JOYSTICK_ADDED;
    case 59: return SDL_EVENT_JOYSTICK_REMOVED;
    case 60: return SDL_EVENT_JOYSTICK_UPDATE_COMPLETE;
    case 61: return SDL_EVENT_JOYSTICK_AXIS_MOTION;
    case 62: return SDL_EVENT_JOYSTICK_BALL_MOTION;
    case 63: return SDL_EVENT_JOYSTICK_HAT_MOTION;
    case 64: return SDL_EVENT_JOYSTICK_BUTTON_DOWN;
    case 65: return SDL_EVENT_JOYSTICK_BUTTON_UP;
    case 66: return SDL_EVENT_JOYSTICK_BATTERY_UPDATED;
    case 67: return SDL_EVENT_GAMEPAD_ADDED;
    case 68: return SDL_EVENT_GAMEPAD_REMOVED;
    case 69: return SDL_EVENT_GAMEPAD_REMAPPED;
    case 70: return SDL_EVENT_GAMEPAD_UPDATE_COMPLETE;
    case 71: return SDL_EVENT_GAMEPAD_STEAM_HANDLE_UPDATED;
    case 72: return SDL_EVENT_GAMEPAD_AXIS_MOTION;
    case 73: return SDL_EVENT_GAMEPAD_BUTTON_DOWN;
    case 74: return SDL_EVENT_GAMEPAD_BUTTON_UP;
    case 75: return SDL_EVENT_GAMEPAD_TOUCHPAD_DOWN;
    case 76: return SDL_EVENT_GAMEPAD_TOUCHPAD_MOTION;
    case 77: return SDL_EVENT_GAMEPAD_TOUCHPAD_UP;
    case 78: return SDL_EVENT_GAMEPAD_SENSOR_UPDATE;
    case 79: return SDL_EVENT_FINGER_DOWN;
    case 80: return SDL_EVENT_FINGER_UP;
    case 81: return SDL_EVENT_FINGER_MOTION;
    case 82: return SDL_EVENT_FINGER_CANCELED;
    case 83: return SDL_EVENT_CLIPBOARD_UPDATE;
    case 84: return SDL_EVENT_DROP_FILE;
    case 85: return SDL_EVENT_DROP_TEXT;
    case 86: return SDL_EVENT_DROP_BEGIN;
    case 87: return SDL_EVENT_DROP_COMPLETE;
    case 88: return SDL_EVENT_DROP_POSITION;
    case 89: return SDL_EVENT_AUDIO_DEVICE_ADDED;
    case 90: return SDL_EVENT_AUDIO_DEVICE_REMOVED;
    case 91: return SDL_EVENT_AUDIO_DEVICE_FORMAT_CHANGED;
    case 92: return SDL_EVENT_SENSOR_UPDATE;
    case 93: return SDL_EVENT_CAMERA_DEVICE_ADDED;
    case 94: return SDL_EVENT_CAMERA_DEVICE_REMOVED;
    case 95: return SDL_EVENT_CAMERA_DEVICE_APPROVED;
    case 96: return SDL_EVENT_CAMERA_DEVICE_DENIED;
    case 97: return SDL_EVENT_RENDER_TARGETS_RESET;
    case 98: return SDL_EVENT_RENDER_DEVICE_RESET;
    case 99: return SDL_EVENT_RENDER_DEVICE_LOST;
    case 100: return SDL_EVENT_PEN_PROXIMITY_IN;
    case 101: return SDL_EVENT_PEN_PROXIMITY_OUT;
    case 102: return SDL_EVENT_PEN_DOWN;
    case 103: return SDL_EVENT_PEN_UP;
    case 104: return SDL_EVENT_PEN_BUTTON_DOWN;
    case 105: return SDL_EVENT_PEN_BUTTON_UP;
    case 106: return SDL_EVENT_PEN_MOTION;
    case 107: return SDL_EVENT_PEN_AXIS;
    case 108: return SDL_EVENT_PINCH_BEGIN;
    case 109: return SDL_EVENT_PINCH_UPDATE;
    case 110: return SDL_EVENT_PINCH_END;
    case 111: return SDL_EVENT_SCREEN_KEYBOARD_SHOWN;
    case 112: return SDL_EVENT_SCREEN_KEYBOARD_HIDDEN;
    default: return 0;
    }
}

uint32_t idris_sdl3_eventFirst(void)
{
    return SDL_EVENT_FIRST;
}

uint32_t idris_sdl3_eventLast(void)
{
    return SDL_EVENT_LAST;
}

void * idris_sdl3_retrieveEvent(uint32_t mode, int64_t timeout, uint32_t minType, uint32_t maxType)
{
    IdrisEventSnapshot *s = SDL_calloc(1, sizeof(*s));
    if (!s) return NULL;
    SDL_Event e;
    SDL_zero(e);
    int result;
    switch (mode) {
    case 0: result = SDL_PollEvent(&e) ? 1 : 0; break;
    case 1: result = SDL_WaitEvent(&e) ? 1 : -1; break;
    case 2: result = SDL_WaitEventTimeout(&e, (Sint32)timeout) ? 1 : 0; break;
    case 3: result = SDL_PeepEvents(&e, 1, SDL_PEEKEVENT, minType, maxType); break;
    case 4: result = SDL_PeepEvents(&e, 1, SDL_GETEVENT, minType, maxType); break;
    default: SDL_SetError("Invalid event retrieval mode"); goto failed;
    }
    if (result < 0) goto failed;
    if (!result) return s;
    s->status = 1;
    s->type = e.type;
    s->timestamp = e.common.timestamp;
    switch (e.type) {
    case SDL_EVENT_QUIT: s->tag = 2; goto family_2;
    case SDL_EVENT_TERMINATING: s->tag = 3; goto family_2;
    case SDL_EVENT_LOW_MEMORY: s->tag = 4; goto family_2;
    case SDL_EVENT_WILL_ENTER_BACKGROUND: s->tag = 5; goto family_2;
    case SDL_EVENT_DID_ENTER_BACKGROUND: s->tag = 6; goto family_2;
    case SDL_EVENT_WILL_ENTER_FOREGROUND: s->tag = 7; goto family_2;
    case SDL_EVENT_DID_ENTER_FOREGROUND: s->tag = 8; goto family_2;
    case SDL_EVENT_LOCALE_CHANGED: s->tag = 9; goto family_2;
    case SDL_EVENT_SYSTEM_THEME_CHANGED: s->tag = 10; goto family_2;
    case SDL_EVENT_KEYMAP_CHANGED: s->tag = 11; goto family_2;
    case SDL_EVENT_DISPLAY_ORIENTATION: s->tag = 12; goto family_3;
    case SDL_EVENT_DISPLAY_ADDED: s->tag = 13; goto family_3;
    case SDL_EVENT_DISPLAY_REMOVED: s->tag = 14; goto family_3;
    case SDL_EVENT_DISPLAY_MOVED: s->tag = 15; goto family_3;
    case SDL_EVENT_DISPLAY_DESKTOP_MODE_CHANGED: s->tag = 16; goto family_3;
    case SDL_EVENT_DISPLAY_CURRENT_MODE_CHANGED: s->tag = 17; goto family_3;
    case SDL_EVENT_DISPLAY_CONTENT_SCALE_CHANGED: s->tag = 18; goto family_3;
    case SDL_EVENT_DISPLAY_USABLE_BOUNDS_CHANGED: s->tag = 19; goto family_3;
    case SDL_EVENT_WINDOW_SHOWN: s->tag = 20; goto family_4;
    case SDL_EVENT_WINDOW_HIDDEN: s->tag = 21; goto family_4;
    case SDL_EVENT_WINDOW_EXPOSED: s->tag = 22; goto family_4;
    case SDL_EVENT_WINDOW_MOVED: s->tag = 23; goto family_4;
    case SDL_EVENT_WINDOW_RESIZED: s->tag = 24; goto family_4;
    case SDL_EVENT_WINDOW_PIXEL_SIZE_CHANGED: s->tag = 25; goto family_4;
    case SDL_EVENT_WINDOW_METAL_VIEW_RESIZED: s->tag = 26; goto family_4;
    case SDL_EVENT_WINDOW_MINIMIZED: s->tag = 27; goto family_4;
    case SDL_EVENT_WINDOW_MAXIMIZED: s->tag = 28; goto family_4;
    case SDL_EVENT_WINDOW_RESTORED: s->tag = 29; goto family_4;
    case SDL_EVENT_WINDOW_MOUSE_ENTER: s->tag = 30; goto family_4;
    case SDL_EVENT_WINDOW_MOUSE_LEAVE: s->tag = 31; goto family_4;
    case SDL_EVENT_WINDOW_FOCUS_GAINED: s->tag = 32; goto family_4;
    case SDL_EVENT_WINDOW_FOCUS_LOST: s->tag = 33; goto family_4;
    case SDL_EVENT_WINDOW_CLOSE_REQUESTED: s->tag = 34; goto family_4;
    case SDL_EVENT_WINDOW_HIT_TEST: s->tag = 35; goto family_4;
    case SDL_EVENT_WINDOW_ICCPROF_CHANGED: s->tag = 36; goto family_4;
    case SDL_EVENT_WINDOW_DISPLAY_CHANGED: s->tag = 37; goto family_4;
    case SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED: s->tag = 38; goto family_4;
    case SDL_EVENT_WINDOW_SAFE_AREA_CHANGED: s->tag = 39; goto family_4;
    case SDL_EVENT_WINDOW_OCCLUDED: s->tag = 40; goto family_4;
    case SDL_EVENT_WINDOW_ENTER_FULLSCREEN: s->tag = 41; goto family_4;
    case SDL_EVENT_WINDOW_LEAVE_FULLSCREEN: s->tag = 42; goto family_4;
    case SDL_EVENT_WINDOW_DESTROYED: s->tag = 43; goto family_4;
    case SDL_EVENT_WINDOW_HDR_STATE_CHANGED: s->tag = 44; goto family_4;
    case SDL_EVENT_KEY_DOWN: s->tag = 45; goto family_5;
    case SDL_EVENT_KEY_UP: s->tag = 46; goto family_5;
    case SDL_EVENT_TEXT_INPUT: s->tag = 47; goto family_6;
    case SDL_EVENT_TEXT_EDITING: s->tag = 48; goto family_7;
    case SDL_EVENT_TEXT_EDITING_CANDIDATES: s->tag = 49; goto family_8;
    case SDL_EVENT_MOUSE_MOTION: s->tag = 50; goto family_9;
    case SDL_EVENT_MOUSE_BUTTON_DOWN: s->tag = 51; goto family_10;
    case SDL_EVENT_MOUSE_BUTTON_UP: s->tag = 52; goto family_10;
    case SDL_EVENT_MOUSE_WHEEL: s->tag = 53; goto family_11;
    case SDL_EVENT_KEYBOARD_ADDED: s->tag = 54; goto family_12;
    case SDL_EVENT_KEYBOARD_REMOVED: s->tag = 55; goto family_12;
    case SDL_EVENT_MOUSE_ADDED: s->tag = 56; goto family_13;
    case SDL_EVENT_MOUSE_REMOVED: s->tag = 57; goto family_13;
    case SDL_EVENT_JOYSTICK_ADDED: s->tag = 58; goto family_14;
    case SDL_EVENT_JOYSTICK_REMOVED: s->tag = 59; goto family_14;
    case SDL_EVENT_JOYSTICK_UPDATE_COMPLETE: s->tag = 60; goto family_14;
    case SDL_EVENT_JOYSTICK_AXIS_MOTION: s->tag = 61; goto family_15;
    case SDL_EVENT_JOYSTICK_BALL_MOTION: s->tag = 62; goto family_16;
    case SDL_EVENT_JOYSTICK_HAT_MOTION: s->tag = 63; goto family_17;
    case SDL_EVENT_JOYSTICK_BUTTON_DOWN: s->tag = 64; goto family_18;
    case SDL_EVENT_JOYSTICK_BUTTON_UP: s->tag = 65; goto family_18;
    case SDL_EVENT_JOYSTICK_BATTERY_UPDATED: s->tag = 66; goto family_19;
    case SDL_EVENT_GAMEPAD_ADDED: s->tag = 67; goto family_20;
    case SDL_EVENT_GAMEPAD_REMOVED: s->tag = 68; goto family_20;
    case SDL_EVENT_GAMEPAD_REMAPPED: s->tag = 69; goto family_20;
    case SDL_EVENT_GAMEPAD_UPDATE_COMPLETE: s->tag = 70; goto family_20;
    case SDL_EVENT_GAMEPAD_STEAM_HANDLE_UPDATED: s->tag = 71; goto family_20;
    case SDL_EVENT_GAMEPAD_AXIS_MOTION: s->tag = 72; goto family_21;
    case SDL_EVENT_GAMEPAD_BUTTON_DOWN: s->tag = 73; goto family_22;
    case SDL_EVENT_GAMEPAD_BUTTON_UP: s->tag = 74; goto family_22;
    case SDL_EVENT_GAMEPAD_TOUCHPAD_DOWN: s->tag = 75; goto family_23;
    case SDL_EVENT_GAMEPAD_TOUCHPAD_MOTION: s->tag = 76; goto family_23;
    case SDL_EVENT_GAMEPAD_TOUCHPAD_UP: s->tag = 77; goto family_23;
    case SDL_EVENT_GAMEPAD_SENSOR_UPDATE: s->tag = 78; goto family_24;
    case SDL_EVENT_FINGER_DOWN: s->tag = 79; goto family_25;
    case SDL_EVENT_FINGER_UP: s->tag = 80; goto family_25;
    case SDL_EVENT_FINGER_MOTION: s->tag = 81; goto family_25;
    case SDL_EVENT_FINGER_CANCELED: s->tag = 82; goto family_25;
    case SDL_EVENT_CLIPBOARD_UPDATE: s->tag = 83; goto family_26;
    case SDL_EVENT_DROP_FILE: s->tag = 84; goto family_27;
    case SDL_EVENT_DROP_TEXT: s->tag = 85; goto family_27;
    case SDL_EVENT_DROP_BEGIN: s->tag = 86; goto family_27;
    case SDL_EVENT_DROP_COMPLETE: s->tag = 87; goto family_27;
    case SDL_EVENT_DROP_POSITION: s->tag = 88; goto family_27;
    case SDL_EVENT_AUDIO_DEVICE_ADDED: s->tag = 89; goto family_28;
    case SDL_EVENT_AUDIO_DEVICE_REMOVED: s->tag = 90; goto family_28;
    case SDL_EVENT_AUDIO_DEVICE_FORMAT_CHANGED: s->tag = 91; goto family_28;
    case SDL_EVENT_SENSOR_UPDATE: s->tag = 92; goto family_29;
    case SDL_EVENT_CAMERA_DEVICE_ADDED: s->tag = 93; goto family_30;
    case SDL_EVENT_CAMERA_DEVICE_REMOVED: s->tag = 94; goto family_30;
    case SDL_EVENT_CAMERA_DEVICE_APPROVED: s->tag = 95; goto family_30;
    case SDL_EVENT_CAMERA_DEVICE_DENIED: s->tag = 96; goto family_30;
    case SDL_EVENT_RENDER_TARGETS_RESET: s->tag = 97; goto family_31;
    case SDL_EVENT_RENDER_DEVICE_RESET: s->tag = 98; goto family_31;
    case SDL_EVENT_RENDER_DEVICE_LOST: s->tag = 99; goto family_31;
    case SDL_EVENT_PEN_PROXIMITY_IN: s->tag = 100; goto family_32;
    case SDL_EVENT_PEN_PROXIMITY_OUT: s->tag = 101; goto family_32;
    case SDL_EVENT_PEN_DOWN: s->tag = 102; goto family_33;
    case SDL_EVENT_PEN_UP: s->tag = 103; goto family_33;
    case SDL_EVENT_PEN_BUTTON_DOWN: s->tag = 104; goto family_34;
    case SDL_EVENT_PEN_BUTTON_UP: s->tag = 105; goto family_34;
    case SDL_EVENT_PEN_MOTION: s->tag = 106; goto family_35;
    case SDL_EVENT_PEN_AXIS: s->tag = 107; goto family_36;
    case SDL_EVENT_PINCH_BEGIN: s->tag = 108; goto family_37;
    case SDL_EVENT_PINCH_UPDATE: s->tag = 109; goto family_37;
    case SDL_EVENT_PINCH_END: s->tag = 110; goto family_37;
    case SDL_EVENT_SCREEN_KEYBOARD_SHOWN: s->tag = 111; goto family_38;
    case SDL_EVENT_SCREEN_KEYBOARD_HIDDEN: s->tag = 112; goto family_38;
    default:
        if (e.type >= SDL_EVENT_USER && e.type < SDL_EVENT_LAST) {
            s->tag = 1; s->family = 1;
            s->u[0] = e.user.windowID; s->u[1] = (uint64_t)(int64_t)e.user.code;
            s->u[2] = e.user.data1 != NULL; s->u[3] = e.user.data2 != NULL;
        }
        return s;
    }
family_2:
    s->family = 2;
    return s;
family_3:
    s->family = 3; s->u[0] = e.display.displayID; s->u[1] = (uint64_t)(int64_t)e.display.data1; s->u[2] = (uint64_t)(int64_t)e.display.data2;
    return s;
family_4:
    s->family = 4; s->u[0] = e.window.windowID; s->u[1] = (uint64_t)(int64_t)e.window.data1; s->u[2] = (uint64_t)(int64_t)e.window.data2;
    return s;
family_5:
    s->family = 5; s->u[0] = e.key.windowID; s->u[1] = e.key.which; s->u[2] = e.key.scancode; s->u[3] = e.key.key; s->u[4] = e.key.mod; s->u[5] = e.key.raw; s->u[6] = e.key.down; s->u[7] = e.key.repeat;
    return s;
family_6:
    s->family = 6; s->u[0] = e.text.windowID; if (!event_copy_text(s, 0, e.text.text)) goto failed;
    return s;
family_7:
    s->family = 7; s->u[0] = e.edit.windowID; s->u[1] = (uint64_t)(int64_t)e.edit.start; s->u[2] = (uint64_t)(int64_t)e.edit.length; if (!event_copy_text(s, 0, e.edit.text)) goto failed;
    return s;
family_8:
    s->family = 8; s->u[0] = e.edit_candidates.windowID; s->u[1] = (uint64_t)(int64_t)e.edit_candidates.selected_candidate; s->u[2] = e.edit_candidates.horizontal; if (!event_copy_list(s, e.edit_candidates.candidates, e.edit_candidates.num_candidates)) goto failed;
    return s;
family_9:
    s->family = 9; s->u[0] = e.motion.windowID; s->u[1] = e.motion.which; s->u[2] = e.motion.state; s->f[0] = e.motion.x; s->f[1] = e.motion.y; s->f[2] = e.motion.xrel; s->f[3] = e.motion.yrel;
    return s;
family_10:
    s->family = 10; s->u[0] = e.button.windowID; s->u[1] = e.button.which; s->u[2] = e.button.button; s->u[3] = e.button.down; s->u[4] = e.button.clicks; s->f[0] = e.button.x; s->f[1] = e.button.y;
    return s;
family_11:
    s->family = 11; s->u[0] = e.wheel.windowID; s->u[1] = e.wheel.which; s->u[2] = e.wheel.direction; s->u[3] = (uint64_t)(int64_t)e.wheel.integer_x; s->u[4] = (uint64_t)(int64_t)e.wheel.integer_y; s->f[0] = e.wheel.x; s->f[1] = e.wheel.y; s->f[2] = e.wheel.mouse_x; s->f[3] = e.wheel.mouse_y;
    return s;
family_12:
    s->family = 12; s->u[0] = e.kdevice.which;
    return s;
family_13:
    s->family = 13; s->u[0] = e.mdevice.which;
    return s;
family_14:
    s->family = 14; s->u[0] = e.jdevice.which;
    return s;
family_15:
    s->family = 15; s->u[0] = e.jaxis.which; s->u[1] = e.jaxis.axis; s->u[2] = (uint64_t)(int64_t)e.jaxis.value;
    return s;
family_16:
    s->family = 16; s->u[0] = e.jball.which; s->u[1] = e.jball.ball; s->u[2] = (uint64_t)(int64_t)e.jball.xrel; s->u[3] = (uint64_t)(int64_t)e.jball.yrel;
    return s;
family_17:
    s->family = 17; s->u[0] = e.jhat.which; s->u[1] = e.jhat.hat; s->u[2] = e.jhat.value;
    return s;
family_18:
    s->family = 18; s->u[0] = e.jbutton.which; s->u[1] = e.jbutton.button; s->u[2] = e.jbutton.down;
    return s;
family_19:
    s->family = 19; s->u[0] = e.jbattery.which; s->u[1] = (uint64_t)(int64_t)e.jbattery.state; s->u[2] = (uint64_t)(int64_t)e.jbattery.percent;
    return s;
family_20:
    s->family = 20; s->u[0] = e.gdevice.which;
    return s;
family_21:
    s->family = 21; s->u[0] = e.gaxis.which; s->u[1] = e.gaxis.axis; s->u[2] = (uint64_t)(int64_t)e.gaxis.value;
    return s;
family_22:
    s->family = 22; s->u[0] = e.gbutton.which; s->u[1] = e.gbutton.button; s->u[2] = e.gbutton.down;
    return s;
family_23:
    s->family = 23; s->u[0] = e.gtouchpad.which; s->u[1] = (uint64_t)(int64_t)e.gtouchpad.touchpad; s->u[2] = (uint64_t)(int64_t)e.gtouchpad.finger; s->f[0] = e.gtouchpad.x; s->f[1] = e.gtouchpad.y; s->f[2] = e.gtouchpad.pressure;
    return s;
family_24:
    s->family = 24; s->u[0] = e.gsensor.which; s->u[1] = (uint64_t)(int64_t)e.gsensor.sensor; s->u[2] = e.gsensor.sensor_timestamp; for (int i = 0; i < 3; ++i) s->f[i] = e.gsensor.data[i];
    return s;
family_25:
    s->family = 25; s->u[0] = e.tfinger.windowID; s->u[1] = e.tfinger.touchID; s->u[2] = e.tfinger.fingerID; s->f[0] = e.tfinger.x; s->f[1] = e.tfinger.y; s->f[2] = e.tfinger.dx; s->f[3] = e.tfinger.dy; s->f[4] = e.tfinger.pressure;
    return s;
family_26:
    s->family = 26; s->u[0] = e.clipboard.owner; if (!event_copy_list(s, e.clipboard.mime_types, e.clipboard.num_mime_types)) goto failed;
    return s;
family_27:
    s->family = 27; s->u[0] = e.drop.windowID; if (e.type != SDL_EVENT_DROP_BEGIN) { s->f[0] = e.drop.x; s->f[1] = e.drop.y; } if (!event_copy_text(s, 0, e.drop.source) || !event_copy_text(s, 1, e.drop.data)) goto failed;
    return s;
family_28:
    s->family = 28; s->u[0] = e.adevice.which; s->u[1] = e.adevice.recording;
    return s;
family_29:
    s->family = 29; s->u[0] = e.sensor.which; s->u[1] = e.sensor.sensor_timestamp; for (int i = 0; i < 6; ++i) s->f[i] = e.sensor.data[i];
    return s;
family_30:
    s->family = 30; s->u[0] = e.cdevice.which;
    return s;
family_31:
    s->family = 31; s->u[0] = e.render.windowID;
    return s;
family_32:
    s->family = 32; s->u[0] = e.pproximity.windowID; s->u[1] = e.pproximity.which;
    return s;
family_33:
    s->family = 33; s->u[0] = e.ptouch.windowID; s->u[1] = e.ptouch.which; s->u[2] = e.ptouch.pen_state; s->u[3] = e.ptouch.eraser; s->u[4] = e.ptouch.down; s->f[0] = e.ptouch.x; s->f[1] = e.ptouch.y;
    return s;
family_34:
    s->family = 34; s->u[0] = e.pbutton.windowID; s->u[1] = e.pbutton.which; s->u[2] = e.pbutton.pen_state; s->u[3] = e.pbutton.button; s->u[4] = e.pbutton.down; s->f[0] = e.pbutton.x; s->f[1] = e.pbutton.y;
    return s;
family_35:
    s->family = 35; s->u[0] = e.pmotion.windowID; s->u[1] = e.pmotion.which; s->u[2] = e.pmotion.pen_state; s->f[0] = e.pmotion.x; s->f[1] = e.pmotion.y;
    return s;
family_36:
    s->family = 36; s->u[0] = e.paxis.windowID; s->u[1] = e.paxis.which; s->u[2] = e.paxis.pen_state; s->u[3] = e.paxis.axis; s->f[0] = e.paxis.x; s->f[1] = e.paxis.y; s->f[2] = e.paxis.value;
    return s;
family_37:
    s->family = 37; s->u[0] = e.pinch.windowID; s->f[0] = e.pinch.scale;
    return s;
family_38:
    s->family = 38;
    return s;
failed:
    free_event_snapshot(s);
    return NULL;
}

void idris_sdl3_destroyEventSnapshot(void * snapshot)
{
    free_event_snapshot(snapshot);
}

uint32_t idris_sdl3_eventSnapshotStatus(void * snapshot)
{
    return ((IdrisEventSnapshot *)snapshot)->status;
}

uint32_t idris_sdl3_eventSnapshotType(void * snapshot)
{
    return ((IdrisEventSnapshot *)snapshot)->type;
}

uint32_t idris_sdl3_eventSnapshotTag(void * snapshot)
{
    return ((IdrisEventSnapshot *)snapshot)->tag;
}

uint32_t idris_sdl3_eventSnapshotFamily(void * snapshot)
{
    return ((IdrisEventSnapshot *)snapshot)->family;
}

uint32_t idris_sdl3_eventSnapshotListCount(void * snapshot)
{
    return ((IdrisEventSnapshot *)snapshot)->count;
}

uint64_t idris_sdl3_eventSnapshotTimestamp(void * snapshot)
{
    return ((IdrisEventSnapshot *)snapshot)->timestamp;
}

uint64_t idris_sdl3_eventSnapshotInt(void * snapshot, uint32_t index)
{
    return index < 8 ? ((IdrisEventSnapshot *)snapshot)->u[index] : 0;
}

double idris_sdl3_eventSnapshotFloat(void * snapshot, uint32_t index)
{
    return index < 6 ? ((IdrisEventSnapshot *)snapshot)->f[index] : 0;
}

char * idris_sdl3_eventSnapshotText(void * snapshot, uint32_t index)
{
    return index < 2 ? ((IdrisEventSnapshot *)snapshot)->text[index] : NULL;
}

char * idris_sdl3_eventSnapshotListText(void * snapshot, uint32_t index)
{
    IdrisEventSnapshot *s = snapshot;
    return index < (uint32_t)s->count ? s->list[index] : NULL;
}

void idris_sdl3_pumpEvents(void)
{
    SDL_PumpEvents();
}

int64_t idris_sdl3_countEvents(uint32_t minType, uint32_t maxType)
{
    return SDL_PeepEvents(NULL, 0, SDL_PEEKEVENT, minType, maxType);
}

uint32_t idris_sdl3_hasEvents(uint32_t minType, uint32_t maxType)
{
    return SDL_HasEvents(minType, maxType);
}

void idris_sdl3_flushEvents(uint32_t minType, uint32_t maxType)
{
    SDL_FlushEvents(minType, maxType);
}

void idris_sdl3_setEventEnabled(uint32_t type, uint32_t enabled)
{
    SDL_SetEventEnabled(type, enabled != 0);
}

uint32_t idris_sdl3_eventEnabled(uint32_t type)
{
    return SDL_EventEnabled(type);
}

uint32_t idris_sdl3_registerUserEvent(void)
{
    return SDL_RegisterEvents(1);
}

uint32_t idris_sdl3_pushUserEvent(uint32_t type, uint32_t window, int64_t code)
{
    if (type < SDL_EVENT_USER || type >= SDL_EVENT_LAST) return SDL_SetError("Invalid user event type");
    SDL_Event event;
    SDL_zero(event);
    event.user.type = type;
    event.user.windowID = window;
    event.user.code = (Sint32)code;
    return SDL_PushEvent(&event);
}

uint32_t idris_sdl3_pushQuitEvent(void)
{
    SDL_Event event;
    SDL_zero(event);
    event.type = SDL_EVENT_QUIT;
    return SDL_PushEvent(&event);
}

char * idris_sdl3_keyName(uint32_t key)
{
    return copy_string(SDL_GetKeyName((SDL_Keycode)key));
}

char * idris_sdl3_scancodeName(uint32_t scan)
{
    return copy_string(SDL_GetScancodeName((SDL_Scancode)scan));
}

uint32_t idris_sdl3_keyFromName(const char * name)
{
    return SDL_GetKeyFromName(name);
}

uint32_t idris_sdl3_scancodeFromName(const char * name)
{
    return SDL_GetScancodeFromName(name);
}

uint32_t idris_sdl3_modifierState(void)
{
    return SDL_GetModState();
}

uint32_t idris_sdl3_modifierMask(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_KMOD_LSHIFT;
    case 1: return SDL_KMOD_RSHIFT;
    case 2: return SDL_KMOD_LCTRL;
    case 3: return SDL_KMOD_RCTRL;
    case 4: return SDL_KMOD_LALT;
    case 5: return SDL_KMOD_RALT;
    case 6: return SDL_KMOD_LGUI;
    case 7: return SDL_KMOD_RGUI;
    case 8: return SDL_KMOD_NUM;
    case 9: return SDL_KMOD_CAPS;
    case 10: return SDL_KMOD_MODE;
    case 11: return SDL_KMOD_SCROLL;
    case 12: return SDL_KMOD_SHIFT;
    case 13: return SDL_KMOD_CTRL;
    case 14: return SDL_KMOD_ALT;
    case 15: return SDL_KMOD_GUI;
    default: return 0;
    }
}

int64_t idris_sdl3_keyPressed(uint32_t scan)
{
    int count = 0;
    const bool *state = SDL_GetKeyboardState(&count);
    if (!state || scan >= (uint32_t)count) { SDL_SetError("Invalid scancode"); return -1; }
    return state[scan] ? 1 : 0;
}

void * idris_sdl3_mouseState(uint32_t relative)
{
    float x, y;
    SDL_MouseButtonFlags buttons = relative ? SDL_GetRelativeMouseState(&x, &y) : SDL_GetMouseState(&x, &y);
    double *s = SDL_malloc(3 * sizeof(*s));
    if (s) { s[0] = x; s[1] = y; s[2] = buttons; }
    return s;
}

uint32_t idris_sdl3_startTextInput(void * window)
{
    return SDL_StartTextInput(window);
}

uint32_t idris_sdl3_stopTextInput(void * window)
{
    return SDL_StopTextInput(window);
}

uint32_t idris_sdl3_clearComposition(void * window)
{
    return SDL_ClearComposition(window);
}

uint32_t idris_sdl3_textInputActive(void * window)
{
    return SDL_TextInputActive(window);
}

uint32_t idris_sdl3_setTextInputArea(void * window, int64_t x, int64_t y, int64_t w, int64_t h, int64_t cursor)
{
    SDL_Rect rect = { (int)x, (int)y, (int)w, (int)h };
    return SDL_SetTextInputArea(window, &rect, (int)cursor);
}

void * idris_sdl3_joystickDeviceList(void)
{
    return SDL_GetJoysticks(NULL);
}

uint32_t idris_sdl3_joystickDeviceCount(void * list)
{
    const SDL_JoystickID *ids = list;
    uint32_t n = 0;
    while (ids[n]) ++n;
    return n;
}

uint64_t idris_sdl3_joystickDeviceAt(void * list, uint32_t index)
{
    return ((const SDL_JoystickID *)list)[index];
}

void * idris_sdl3_gamepadDeviceList(void)
{
    return SDL_GetGamepads(NULL);
}

uint32_t idris_sdl3_gamepadDeviceCount(void * list)
{
    const SDL_JoystickID *ids = list;
    uint32_t n = 0;
    while (ids[n]) ++n;
    return n;
}

uint64_t idris_sdl3_gamepadDeviceAt(void * list, uint32_t index)
{
    return ((const SDL_JoystickID *)list)[index];
}

void * idris_sdl3_hapticDeviceList(void)
{
    return SDL_GetHaptics(NULL);
}

uint32_t idris_sdl3_hapticDeviceCount(void * list)
{
    const SDL_HapticID *ids = list;
    uint32_t n = 0;
    while (ids[n]) ++n;
    return n;
}

uint64_t idris_sdl3_hapticDeviceAt(void * list, uint32_t index)
{
    return ((const SDL_HapticID *)list)[index];
}

void * idris_sdl3_sensorDeviceList(void)
{
    return SDL_GetSensors(NULL);
}

uint32_t idris_sdl3_sensorDeviceCount(void * list)
{
    const SDL_SensorID *ids = list;
    uint32_t n = 0;
    while (ids[n]) ++n;
    return n;
}

uint64_t idris_sdl3_sensorDeviceAt(void * list, uint32_t index)
{
    return ((const SDL_SensorID *)list)[index];
}

void * idris_sdl3_touchDeviceList(void)
{
    return SDL_GetTouchDevices(NULL);
}

uint32_t idris_sdl3_touchDeviceCount(void * list)
{
    const SDL_TouchID *ids = list;
    uint32_t n = 0;
    while (ids[n]) ++n;
    return n;
}

uint64_t idris_sdl3_touchDeviceAt(void * list, uint32_t index)
{
    return ((const SDL_TouchID *)list)[index];
}

void * idris_sdl3_openJoystick(uint32_t id)
{
    return SDL_OpenJoystick(id);
}

void idris_sdl3_closeJoystick(void * device)
{
    SDL_CloseJoystick(device);
}

uint32_t idris_sdl3_joystickID(void * device)
{
    return SDL_GetJoystickID(device);
}

char * idris_sdl3_joystickName(void * device)
{
    return copy_string(SDL_GetJoystickName(device));
}

char * idris_sdl3_joystickNameForID(uint32_t id)
{
    return copy_string(SDL_GetJoystickNameForID(id));
}

void * idris_sdl3_openGamepad(uint32_t id)
{
    return SDL_OpenGamepad(id);
}

void idris_sdl3_closeGamepad(void * device)
{
    SDL_CloseGamepad(device);
}

uint32_t idris_sdl3_gamepadID(void * device)
{
    return SDL_GetGamepadID(device);
}

char * idris_sdl3_gamepadName(void * device)
{
    return copy_string(SDL_GetGamepadName(device));
}

char * idris_sdl3_gamepadNameForID(uint32_t id)
{
    return copy_string(SDL_GetGamepadNameForID(id));
}

void * idris_sdl3_openSensor(uint32_t id)
{
    return SDL_OpenSensor(id);
}

void idris_sdl3_closeSensor(void * device)
{
    SDL_CloseSensor(device);
}

uint32_t idris_sdl3_sensorID(void * device)
{
    return SDL_GetSensorID(device);
}

char * idris_sdl3_sensorName(void * device)
{
    return copy_string(SDL_GetSensorName(device));
}

char * idris_sdl3_sensorNameForID(uint32_t id)
{
    return copy_string(SDL_GetSensorNameForID(id));
}

void * idris_sdl3_openHaptic(uint32_t id)
{
    return SDL_OpenHaptic(id);
}

void idris_sdl3_closeHaptic(void * device)
{
    SDL_CloseHaptic(device);
}

uint32_t idris_sdl3_hapticID(void * device)
{
    return SDL_GetHapticID(device);
}

char * idris_sdl3_hapticName(void * device)
{
    return copy_string(SDL_GetHapticName(device));
}

char * idris_sdl3_hapticNameForID(uint32_t id)
{
    return copy_string(SDL_GetHapticNameForID(id));
}

char * idris_sdl3_joystickPath(void * device)
{
    return copy_string(SDL_GetJoystickPath(device));
}

char * idris_sdl3_joystickSerial(void * device)
{
    return copy_string(SDL_GetJoystickSerial(device));
}

uint32_t idris_sdl3_joystickVendor(void * device)
{
    return SDL_GetJoystickVendor(device);
}

uint32_t idris_sdl3_joystickProduct(void * device)
{
    return SDL_GetJoystickProduct(device);
}

uint32_t idris_sdl3_joystickProductVersion(void * device)
{
    return SDL_GetJoystickProductVersion(device);
}

uint32_t idris_sdl3_joystickFirmwareVersion(void * device)
{
    return SDL_GetJoystickFirmwareVersion(device);
}

int64_t idris_sdl3_joystickType(void * device)
{
    return SDL_GetJoystickType(device);
}

uint32_t idris_sdl3_joystickConnected(void * device)
{
    return SDL_JoystickConnected(device);
}

int64_t idris_sdl3_joystickPlayerIndex(void * device)
{
    return SDL_GetJoystickPlayerIndex(device);
}

uint32_t idris_sdl3_setJoystickPlayerIndex(void * device, int64_t index)
{
    return SDL_SetJoystickPlayerIndex(device, (int)index);
}

void * idris_sdl3_joystickPower(void * device)
{
    int percent = -1;
    SDL_PowerState state = SDL_GetJoystickPowerInfo(device, &percent);
    if (state == SDL_POWERSTATE_ERROR) return NULL;
    return copy_ints4(state, percent, 0, 0);
}

int64_t idris_sdl3_joystickCapabilities(void * device)
{
    SDL_PropertiesID props = SDL_GetJoystickProperties(device);
    if (!props) return -1;
    return (SDL_GetBooleanProperty(props, SDL_PROP_JOYSTICK_CAP_MONO_LED_BOOLEAN, false) ? 1 : 0) |
           (SDL_GetBooleanProperty(props, SDL_PROP_JOYSTICK_CAP_RGB_LED_BOOLEAN, false) ? 2 : 0) |
           (SDL_GetBooleanProperty(props, SDL_PROP_JOYSTICK_CAP_PLAYER_LED_BOOLEAN, false) ? 4 : 0) |
           (SDL_GetBooleanProperty(props, SDL_PROP_JOYSTICK_CAP_RUMBLE_BOOLEAN, false) ? 8 : 0) |
           (SDL_GetBooleanProperty(props, SDL_PROP_JOYSTICK_CAP_TRIGGER_RUMBLE_BOOLEAN, false) ? 16 : 0);
}

uint32_t idris_sdl3_joystickRumble(void * device, uint32_t low, uint32_t high, uint32_t ms)
{
    return SDL_RumbleJoystick(device, (Uint16)low, (Uint16)high, ms);
}

uint32_t idris_sdl3_joystickRumbleTriggers(void * device, uint32_t low, uint32_t high, uint32_t ms)
{
    return SDL_RumbleJoystickTriggers(device, (Uint16)low, (Uint16)high, ms);
}

uint32_t idris_sdl3_joystickLED(void * device, uint8_t r, uint8_t g, uint8_t b)
{
    return SDL_SetJoystickLED(device, r, g, b);
}

uint32_t idris_sdl3_joystickEventsEnabled(void)
{
    return SDL_JoystickEventsEnabled();
}

void idris_sdl3_setJoystickEventsEnabled(uint32_t enabled)
{
    SDL_SetJoystickEventsEnabled(enabled != 0);
}

void idris_sdl3_updateJoysticks(void)
{
    SDL_UpdateJoysticks();
}

char * idris_sdl3_gamepadPath(void * device)
{
    return copy_string(SDL_GetGamepadPath(device));
}

char * idris_sdl3_gamepadSerial(void * device)
{
    return copy_string(SDL_GetGamepadSerial(device));
}

uint32_t idris_sdl3_gamepadVendor(void * device)
{
    return SDL_GetGamepadVendor(device);
}

uint32_t idris_sdl3_gamepadProduct(void * device)
{
    return SDL_GetGamepadProduct(device);
}

uint32_t idris_sdl3_gamepadProductVersion(void * device)
{
    return SDL_GetGamepadProductVersion(device);
}

uint32_t idris_sdl3_gamepadFirmwareVersion(void * device)
{
    return SDL_GetGamepadFirmwareVersion(device);
}

int64_t idris_sdl3_gamepadType(void * device)
{
    return SDL_GetGamepadType(device);
}

uint32_t idris_sdl3_gamepadConnected(void * device)
{
    return SDL_GamepadConnected(device);
}

int64_t idris_sdl3_gamepadPlayerIndex(void * device)
{
    return SDL_GetGamepadPlayerIndex(device);
}

uint32_t idris_sdl3_setGamepadPlayerIndex(void * device, int64_t index)
{
    return SDL_SetGamepadPlayerIndex(device, (int)index);
}

void * idris_sdl3_gamepadPower(void * device)
{
    int percent = -1;
    SDL_PowerState state = SDL_GetGamepadPowerInfo(device, &percent);
    if (state == SDL_POWERSTATE_ERROR) return NULL;
    return copy_ints4(state, percent, 0, 0);
}

int64_t idris_sdl3_gamepadCapabilities(void * device)
{
    SDL_PropertiesID props = SDL_GetGamepadProperties(device);
    if (!props) return -1;
    return (SDL_GetBooleanProperty(props, SDL_PROP_GAMEPAD_CAP_MONO_LED_BOOLEAN, false) ? 1 : 0) |
           (SDL_GetBooleanProperty(props, SDL_PROP_GAMEPAD_CAP_RGB_LED_BOOLEAN, false) ? 2 : 0) |
           (SDL_GetBooleanProperty(props, SDL_PROP_GAMEPAD_CAP_PLAYER_LED_BOOLEAN, false) ? 4 : 0) |
           (SDL_GetBooleanProperty(props, SDL_PROP_GAMEPAD_CAP_RUMBLE_BOOLEAN, false) ? 8 : 0) |
           (SDL_GetBooleanProperty(props, SDL_PROP_GAMEPAD_CAP_TRIGGER_RUMBLE_BOOLEAN, false) ? 16 : 0);
}

uint32_t idris_sdl3_gamepadRumble(void * device, uint32_t low, uint32_t high, uint32_t ms)
{
    return SDL_RumbleGamepad(device, (Uint16)low, (Uint16)high, ms);
}

uint32_t idris_sdl3_gamepadRumbleTriggers(void * device, uint32_t low, uint32_t high, uint32_t ms)
{
    return SDL_RumbleGamepadTriggers(device, (Uint16)low, (Uint16)high, ms);
}

uint32_t idris_sdl3_gamepadLED(void * device, uint8_t r, uint8_t g, uint8_t b)
{
    return SDL_SetGamepadLED(device, r, g, b);
}

uint32_t idris_sdl3_gamepadEventsEnabled(void)
{
    return SDL_GamepadEventsEnabled();
}

void idris_sdl3_setGamepadEventsEnabled(uint32_t enabled)
{
    SDL_SetGamepadEventsEnabled(enabled != 0);
}

void idris_sdl3_updateGamepads(void)
{
    SDL_UpdateGamepads();
}

int64_t idris_sdl3_joystickNumAxes(void * device)
{
    return SDL_GetNumJoystickAxes(device);
}

int64_t idris_sdl3_joystickNumButtons(void * device)
{
    return SDL_GetNumJoystickButtons(device);
}

int64_t idris_sdl3_joystickNumHats(void * device)
{
    return SDL_GetNumJoystickHats(device);
}

int64_t idris_sdl3_joystickNumBalls(void * device)
{
    return SDL_GetNumJoystickBalls(device);
}

int64_t idris_sdl3_joystickAxis(void * device, uint32_t index)
{
    SDL_LockJoysticks();
    int n = SDL_GetNumJoystickAxes(device);
    int64_t value = 65536;
    if (n >= 0 && index < (uint32_t)n && SDL_JoystickConnected(device)) {
        SDL_ClearError();
        value = SDL_GetJoystickAxis(device, (int)index);
        if (*SDL_GetError()) value = 65536;
    } else SDL_SetError("Invalid joystick index or disconnected device");
    SDL_UnlockJoysticks();
    return value;
}

int64_t idris_sdl3_joystickButton(void * device, uint32_t index)
{
    SDL_LockJoysticks();
    int n = SDL_GetNumJoystickButtons(device);
    int64_t value = -1;
    if (n >= 0 && index < (uint32_t)n && SDL_JoystickConnected(device)) {
        SDL_ClearError();
        value = SDL_GetJoystickButton(device, (int)index);
        if (*SDL_GetError()) value = -1;
    } else SDL_SetError("Invalid joystick index or disconnected device");
    SDL_UnlockJoysticks();
    return value;
}

int64_t idris_sdl3_joystickHat(void * device, uint32_t index)
{
    SDL_LockJoysticks();
    int n = SDL_GetNumJoystickHats(device);
    int64_t value = -1;
    if (n >= 0 && index < (uint32_t)n && SDL_JoystickConnected(device)) {
        SDL_ClearError();
        value = SDL_GetJoystickHat(device, (int)index);
        if (*SDL_GetError()) value = -1;
    } else SDL_SetError("Invalid joystick index or disconnected device");
    SDL_UnlockJoysticks();
    return value;
}

void * idris_sdl3_joystickBall(void * device, uint32_t index)
{
    int x, y;
    if (index > INT_MAX) { SDL_SetError("Invalid ball index"); return NULL; }
    void *snapshot = SDL_malloc(4 * sizeof(int64_t));
    if (!snapshot) return NULL;
    if (!SDL_GetJoystickBall(device, (int)index, &x, &y)) { SDL_free(snapshot); return NULL; }
    int64_t *s = snapshot;
    s[0] = x; s[1] = y; s[2] = 0; s[3] = 0;
    return s;
}

uint8_t idris_sdl3_hatStateCode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_HAT_CENTERED;
    case 1: return SDL_HAT_UP;
    case 2: return SDL_HAT_RIGHT;
    case 3: return SDL_HAT_DOWN;
    case 4: return SDL_HAT_LEFT;
    case 5: return SDL_HAT_RIGHTUP;
    case 6: return SDL_HAT_RIGHTDOWN;
    case 7: return SDL_HAT_LEFTUP;
    case 8: return SDL_HAT_LEFTDOWN;
    default: return SDL_HAT_CENTERED;
    }
}

char * idris_sdl3_joystickGUID(void * device)
{
    char value[33];
    SDL_GUIDToString(SDL_GetJoystickGUID(device), value, sizeof(value));
    return copy_string(value);
}

uint32_t idris_sdl3_isJoystickVirtual(uint32_t id)
{
    return SDL_IsJoystickVirtual(id);
}

uint32_t idris_sdl3_isGamepad(uint32_t id)
{
    return SDL_IsGamepad(id);
}

int64_t idris_sdl3_gamepadAxisCode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GAMEPAD_AXIS_LEFTX;
    case 1: return SDL_GAMEPAD_AXIS_LEFTY;
    case 2: return SDL_GAMEPAD_AXIS_RIGHTX;
    case 3: return SDL_GAMEPAD_AXIS_RIGHTY;
    case 4: return SDL_GAMEPAD_AXIS_LEFT_TRIGGER;
    case 5: return SDL_GAMEPAD_AXIS_RIGHT_TRIGGER;
    default: return SDL_GAMEPAD_AXIS_INVALID;
    }
}

uint32_t idris_sdl3_gamepadHasAxis(void * device, int64_t code)
{
    return SDL_GamepadHasAxis(device, (SDL_GamepadAxis)code);
}

int64_t idris_sdl3_gamepadAxis(void * device, int64_t code)
{
    SDL_LockJoysticks();
    int64_t value = 65536;
    if (SDL_GamepadConnected(device) && SDL_GamepadHasAxis(device, (SDL_GamepadAxis)code)) {
        SDL_ClearError();
        value = SDL_GetGamepadAxis(device, (SDL_GamepadAxis)code);
        if (*SDL_GetError()) value = 65536;
    } else SDL_SetError("Unavailable gamepad axis");
    SDL_UnlockJoysticks();
    return value;
}

int64_t idris_sdl3_gamepadButtonCode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GAMEPAD_BUTTON_SOUTH;
    case 1: return SDL_GAMEPAD_BUTTON_EAST;
    case 2: return SDL_GAMEPAD_BUTTON_WEST;
    case 3: return SDL_GAMEPAD_BUTTON_NORTH;
    case 4: return SDL_GAMEPAD_BUTTON_BACK;
    case 5: return SDL_GAMEPAD_BUTTON_GUIDE;
    case 6: return SDL_GAMEPAD_BUTTON_START;
    case 7: return SDL_GAMEPAD_BUTTON_LEFT_STICK;
    case 8: return SDL_GAMEPAD_BUTTON_RIGHT_STICK;
    case 9: return SDL_GAMEPAD_BUTTON_LEFT_SHOULDER;
    case 10: return SDL_GAMEPAD_BUTTON_RIGHT_SHOULDER;
    case 11: return SDL_GAMEPAD_BUTTON_DPAD_UP;
    case 12: return SDL_GAMEPAD_BUTTON_DPAD_DOWN;
    case 13: return SDL_GAMEPAD_BUTTON_DPAD_LEFT;
    case 14: return SDL_GAMEPAD_BUTTON_DPAD_RIGHT;
    case 15: return SDL_GAMEPAD_BUTTON_MISC1;
    case 16: return SDL_GAMEPAD_BUTTON_RIGHT_PADDLE1;
    case 17: return SDL_GAMEPAD_BUTTON_LEFT_PADDLE1;
    case 18: return SDL_GAMEPAD_BUTTON_RIGHT_PADDLE2;
    case 19: return SDL_GAMEPAD_BUTTON_LEFT_PADDLE2;
    case 20: return SDL_GAMEPAD_BUTTON_TOUCHPAD;
    case 21: return SDL_GAMEPAD_BUTTON_MISC2;
    case 22: return SDL_GAMEPAD_BUTTON_MISC3;
    case 23: return SDL_GAMEPAD_BUTTON_MISC4;
    case 24: return SDL_GAMEPAD_BUTTON_MISC5;
    case 25: return SDL_GAMEPAD_BUTTON_MISC6;
    default: return SDL_GAMEPAD_BUTTON_INVALID;
    }
}

uint32_t idris_sdl3_gamepadHasButton(void * device, int64_t code)
{
    return SDL_GamepadHasButton(device, (SDL_GamepadButton)code);
}

int64_t idris_sdl3_gamepadButton(void * device, int64_t code)
{
    SDL_LockJoysticks();
    int64_t value = -1;
    if (SDL_GamepadConnected(device) && SDL_GamepadHasButton(device, (SDL_GamepadButton)code)) {
        SDL_ClearError();
        value = SDL_GetGamepadButton(device, (SDL_GamepadButton)code);
        if (*SDL_GetError()) value = -1;
    } else SDL_SetError("Unavailable gamepad button");
    SDL_UnlockJoysticks();
    return value;
}

char * idris_sdl3_gamepadMapping(void * device)
{
    return SDL_GetGamepadMapping(device);
}

int64_t idris_sdl3_addGamepadMapping(const char * mapping)
{
    return SDL_AddGamepadMapping(mapping);
}

uint32_t idris_sdl3_setGamepadMapping(uint32_t id, const char * mapping)
{
    return SDL_SetGamepadMapping(id, mapping);
}

int64_t idris_sdl3_gamepadNumTouchpads(void * device)
{
    return SDL_GetNumGamepadTouchpads(device);
}

int64_t idris_sdl3_gamepadNumTouchpadFingers(void * device, uint32_t pad)
{
    if (pad > INT_MAX || pad >= (uint32_t)SDL_GetNumGamepadTouchpads(device) || !SDL_GamepadConnected(device)) { SDL_SetError("Invalid touchpad index"); return -1; }
    return SDL_GetNumGamepadTouchpadFingers(device, (int)pad);
}

void * idris_sdl3_gamepadTouchpadFinger(void * device, uint32_t pad, uint32_t finger)
{
    bool down;
    float x, y, pressure;
    if (pad > INT_MAX || finger > INT_MAX) { SDL_SetError("Invalid touchpad index"); return NULL; }
    if (!SDL_GetGamepadTouchpadFinger(device, (int)pad, (int)finger, &down, &x, &y, &pressure)) return NULL;
    double *s = SDL_malloc(4 * sizeof(*s));
    if (s) { s[0] = down; s[1] = x; s[2] = y; s[3] = pressure; }
    return s;
}

int64_t idris_sdl3_sensorTypeCode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_SENSOR_UNKNOWN;
    case 1: return SDL_SENSOR_ACCEL;
    case 2: return SDL_SENSOR_GYRO;
    case 3: return SDL_SENSOR_ACCEL_L;
    case 4: return SDL_SENSOR_GYRO_L;
    case 5: return SDL_SENSOR_ACCEL_R;
    case 6: return SDL_SENSOR_GYRO_R;
    default: return SDL_SENSOR_INVALID;
    }
}

int64_t idris_sdl3_sensorType(void * device)
{
    return SDL_GetSensorType(device);
}

int64_t idris_sdl3_sensorNonPortableType(void * device)
{
    return SDL_GetSensorNonPortableType(device);
}

void idris_sdl3_updateSensors(void)
{
    SDL_UpdateSensors();
}

uint32_t idris_sdl3_gamepadHasSensor(void * device, int64_t kind)
{
    return SDL_GamepadHasSensor(device, (SDL_SensorType)kind);
}

uint32_t idris_sdl3_gamepadSensorEnabled(void * device, int64_t kind)
{
    return SDL_GamepadSensorEnabled(device, (SDL_SensorType)kind);
}

uint32_t idris_sdl3_gamepadSetSensorEnabled(void * device, int64_t kind, uint32_t enabled)
{
    return SDL_SetGamepadSensorEnabled(device, (SDL_SensorType)kind, enabled != 0);
}

double idris_sdl3_gamepadSensorRate(void * device, int64_t kind)
{
    return SDL_GetGamepadSensorDataRate(device, (SDL_SensorType)kind);
}

void * idris_sdl3_sensorSample(void * device, uint32_t count)
{
    if (!count || count > 16) { SDL_SetError("Sensor sample count must be 1 to 16"); return NULL; }
    float samples[16] = {0};
    if (!SDL_GetSensorData(device, samples, (int)count)) return NULL;
    double *s = SDL_malloc(count * sizeof(*s));
    if (s) for (uint32_t i = 0; i < count; ++i) s[i] = samples[i];
    return s;
}

void * idris_sdl3_gamepadSensorSample(void * device, int64_t kind, uint32_t count)
{
    if (!count || count > 16) { SDL_SetError("Sensor sample count must be 1 to 16"); return NULL; }
    float samples[16] = {0};
    if (!SDL_GetGamepadSensorData(device, (SDL_SensorType)kind, samples, (int)count)) return NULL;
    double *s = SDL_malloc(count * sizeof(*s));
    if (s) for (uint32_t i = 0; i < count; ++i) s[i] = samples[i];
    return s;
}

char * idris_sdl3_touchDeviceName(uint64_t id)
{
    return copy_string(SDL_GetTouchDeviceName(id));
}

int64_t idris_sdl3_touchDeviceType(uint64_t id)
{
    return SDL_GetTouchDeviceType(id);
}

void * idris_sdl3_touchFingers(uint64_t id)
{
    return SDL_GetTouchFingers(id, NULL);
}

uint32_t idris_sdl3_touchFingerCount(void * list)
{
    SDL_Finger * const *fingers = list;
    uint32_t n = 0;
    while (fingers[n]) ++n;
    return n;
}

uint64_t idris_sdl3_touchFingerID(void * list, uint32_t index)
{
    return ((SDL_Finger **)list)[index]->id;
}

double idris_sdl3_touchFingerValue(void * list, uint32_t index, uint32_t field)
{
    const SDL_Finger *finger = ((SDL_Finger **)list)[index];
    switch (field) { case 0: return finger->x; case 1: return finger->y; case 2: return finger->pressure; default: return 0; }
}

int64_t idris_sdl3_penDeviceType(uint32_t id)
{
    return SDL_GetPenDeviceType(id);
}

int64_t idris_sdl3_penAxisCode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_PEN_AXIS_PRESSURE;
    case 1: return SDL_PEN_AXIS_XTILT;
    case 2: return SDL_PEN_AXIS_YTILT;
    case 3: return SDL_PEN_AXIS_DISTANCE;
    case 4: return SDL_PEN_AXIS_ROTATION;
    case 5: return SDL_PEN_AXIS_SLIDER;
    case 6: return SDL_PEN_AXIS_TANGENTIAL_PRESSURE;
    default: return -1;
    }
}

uint32_t idris_sdl3_touchMouseID(void)
{
    return SDL_TOUCH_MOUSEID;
}

uint32_t idris_sdl3_penMouseID(void)
{
    return SDL_PEN_MOUSEID;
}

uint64_t idris_sdl3_mouseTouchID(void)
{
    return SDL_MOUSE_TOUCHID;
}

uint64_t idris_sdl3_penTouchID(void)
{
    return SDL_PEN_TOUCHID;
}

uint32_t idris_sdl3_attachVirtualJoystick(const char * name, uint32_t gamepad, uint32_t axes, uint32_t buttons, uint32_t hats, uint32_t balls, uint32_t vendor, uint32_t product)
{
    if (axes > 255 || buttons > 255 || hats > 255 || balls > 255) { SDL_SetError("Virtual control count exceeds 255"); return 0; }
    static const SDL_VirtualJoystickTouchpadDesc touchpad = { .nfingers = 2 };
    static const SDL_VirtualJoystickSensorDesc sensors[] = {
        { SDL_SENSOR_ACCEL, 60.0f }, { SDL_SENSOR_GYRO, 60.0f }
    };
    SDL_VirtualJoystickDesc desc;
    SDL_INIT_INTERFACE(&desc);
    desc.name = name;
    desc.vendor_id = (Uint16)vendor;
    desc.product_id = (Uint16)product;
    if (gamepad) {
        if (gamepad == 2) {
            desc.ntouchpads = 1; desc.touchpads = &touchpad;
            desc.nsensors = 2; desc.sensors = sensors;
            desc.SetSensorsEnabled = virtual_sensors_enabled;
        }
        desc.type = SDL_JOYSTICK_TYPE_GAMEPAD;
        desc.naxes = SDL_GAMEPAD_AXIS_COUNT;
        desc.nbuttons = SDL_GAMEPAD_BUTTON_COUNT;
        for (int i = 0; i < SDL_GAMEPAD_AXIS_COUNT && i < 32; ++i) desc.axis_mask |= UINT32_C(1) << i;
        for (int i = 0; i < SDL_GAMEPAD_BUTTON_COUNT && i < 32; ++i) desc.button_mask |= UINT32_C(1) << i;
    } else {
        desc.type = SDL_JOYSTICK_TYPE_UNKNOWN;
        desc.naxes = (Uint16)axes; desc.nbuttons = (Uint16)buttons;
        desc.nhats = (Uint16)hats; desc.nballs = (Uint16)balls;
    }
    return SDL_AttachVirtualJoystick(&desc);
}

uint32_t idris_sdl3_detachVirtualJoystick(uint32_t id)
{
    return SDL_DetachVirtualJoystick(id);
}

uint32_t idris_sdl3_virtualJoystickAxis(void * device, uint32_t index, int64_t value)
{
    if (index > INT_MAX) return SDL_SetError("Invalid virtual control index");
    return SDL_SetJoystickVirtualAxis(device, (int)index, (Sint16)value);
}

uint32_t idris_sdl3_virtualJoystickButton(void * device, uint32_t index, uint32_t value)
{
    if (index > INT_MAX) return SDL_SetError("Invalid virtual control index");
    return SDL_SetJoystickVirtualButton(device, (int)index, value != 0);
}

uint32_t idris_sdl3_virtualJoystickHat(void * device, uint32_t index, uint8_t value)
{
    if (index > INT_MAX) return SDL_SetError("Invalid virtual control index");
    return SDL_SetJoystickVirtualHat(device, (int)index, value);
}

uint32_t idris_sdl3_virtualJoystickBall(void * device, uint32_t index, int64_t x, int64_t y)
{
    SDL_LockJoysticks();
    int n = SDL_GetNumJoystickBalls(device);
    bool result;
    if (n >= 0 && index < (uint32_t)n && SDL_JoystickConnected(device)) {
        result = SDL_SetJoystickVirtualBall(device, (int)index, (Sint16)x, (Sint16)y);
    } else {
        result = SDL_SetError("Invalid virtual trackball index or disconnected device");
    }
    SDL_UnlockJoysticks();
    return result;
}

uint32_t idris_sdl3_virtualJoystickTouchpad(void * device, uint32_t pad, uint32_t finger, uint32_t down, double x, double y, double pressure)
{
    if (pad > INT_MAX || finger > INT_MAX ||
        !(x >= 0 && x <= 1 && y >= 0 && y <= 1 && pressure >= 0 && pressure <= 1))
        return SDL_SetError("Invalid virtual touchpad state");
    return SDL_SetJoystickVirtualTouchpad(device, (int)pad, (int)finger, down != 0, (float)x, (float)y, (float)pressure);
}

uint32_t idris_sdl3_virtualJoystickSensor(void * device, int64_t kind, uint64_t timestamp, double x, double y, double z)
{
    if (!valid_float(x) || !valid_float(y) || !valid_float(z)) return SDL_SetError("Invalid sensor sample");
    float samples[3] = { (float)x, (float)y, (float)z };
    return SDL_SendJoystickVirtualSensorData(device, (SDL_SensorType)kind, timestamp, samples, 3);
}

void * idris_sdl3_openHapticFromJoystick(void * device)
{
    return SDL_OpenHapticFromJoystick(device);
}

uint32_t idris_sdl3_isJoystickHaptic(void * device)
{
    return SDL_IsJoystickHaptic(device);
}

int64_t idris_sdl3_hapticAxes(void * device)
{
    return SDL_GetNumHapticAxes(device);
}

int64_t idris_sdl3_hapticMaxEffects(void * device)
{
    return SDL_GetMaxHapticEffects(device);
}

int64_t idris_sdl3_hapticMaxPlaying(void * device)
{
    return SDL_GetMaxHapticEffectsPlaying(device);
}

uint32_t idris_sdl3_hapticFeatures(void * device)
{
    return SDL_GetHapticFeatures(device);
}

uint32_t idris_sdl3_hapticFeatureCode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_HAPTIC_CONSTANT;
    case 1: return SDL_HAPTIC_SINE;
    case 2: return SDL_HAPTIC_LEFTRIGHT;
    case 3: return SDL_HAPTIC_TRIANGLE;
    case 4: return SDL_HAPTIC_SAWTOOTHUP;
    case 5: return SDL_HAPTIC_SAWTOOTHDOWN;
    case 6: return SDL_HAPTIC_RAMP;
    case 7: return SDL_HAPTIC_SPRING;
    case 8: return SDL_HAPTIC_DAMPER;
    case 9: return SDL_HAPTIC_INERTIA;
    case 10: return SDL_HAPTIC_FRICTION;
    case 11: return SDL_HAPTIC_CUSTOM;
    case 12: return SDL_HAPTIC_GAIN;
    case 13: return SDL_HAPTIC_AUTOCENTER;
    case 14: return SDL_HAPTIC_STATUS;
    case 15: return SDL_HAPTIC_PAUSE;
    default: return 0;
    }
}

uint32_t idris_sdl3_hapticRumbleSupported(void * device)
{
    return SDL_HapticRumbleSupported(device);
}

uint32_t idris_sdl3_hapticInitRumble(void * device)
{
    return SDL_InitHapticRumble(device);
}

uint32_t idris_sdl3_hapticStopRumble(void * device)
{
    return SDL_StopHapticRumble(device);
}

uint32_t idris_sdl3_hapticPause(void * device)
{
    return SDL_PauseHaptic(device);
}

uint32_t idris_sdl3_hapticResume(void * device)
{
    return SDL_ResumeHaptic(device);
}

uint32_t idris_sdl3_hapticStopEffects(void * device)
{
    return SDL_StopHapticEffects(device);
}

uint32_t idris_sdl3_hapticPlayRumble(void * device, double strength, uint32_t ms)
{
    if (!(strength >= 0 && strength <= 1)) return SDL_SetError("Rumble strength must be 0 to 1");
    return SDL_PlayHapticRumble(device, (float)strength, ms);
}

uint32_t idris_sdl3_hapticSetGain(void * device, uint32_t percent)
{
    if (percent > 100) return SDL_SetError("Percentage exceeds 100");
    return SDL_SetHapticGain(device, (int)percent);
}

uint32_t idris_sdl3_hapticSetAutocenter(void * device, uint32_t percent)
{
    if (percent > 100) return SDL_SetError("Percentage exceeds 100");
    return SDL_SetHapticAutocenter(device, (int)percent);
}

int64_t idris_sdl3_hapticCreateEffect(void * device, uint32_t kind, uint32_t ms, int64_t direction, int64_t magnitude, uint32_t period, uint32_t attack, uint32_t fade, uint32_t large, uint32_t small)
{
    SDL_HapticEffect effect;
    SDL_zero(effect);
    if (kind == 0) {
        effect.type = SDL_HAPTIC_CONSTANT; effect.constant.direction.type = SDL_HAPTIC_POLAR;
        effect.constant.direction.dir[0] = (Sint32)direction; effect.constant.length = ms;
        effect.constant.level = (Sint16)magnitude; effect.constant.attack_length = (Uint16)attack;
        effect.constant.fade_length = (Uint16)fade;
    } else if (kind == 1) {
        effect.type = SDL_HAPTIC_SINE; effect.periodic.direction.type = SDL_HAPTIC_POLAR;
        effect.periodic.direction.dir[0] = (Sint32)direction; effect.periodic.length = ms;
        effect.periodic.period = (Uint16)period; effect.periodic.magnitude = (Sint16)magnitude;
        effect.periodic.attack_length = (Uint16)attack; effect.periodic.fade_length = (Uint16)fade;
    } else if (kind == 2) {
        effect.type = SDL_HAPTIC_LEFTRIGHT; effect.leftright.length = ms;
        effect.leftright.large_magnitude = (Uint16)large; effect.leftright.small_magnitude = (Uint16)small;
    } else { SDL_SetError("Unsupported haptic effect kind"); return -1; }
    return SDL_CreateHapticEffect(device, &effect);
}

uint32_t idris_sdl3_hapticEffectSupported(void * device, uint32_t kind, uint32_t ms, int64_t direction, int64_t magnitude, uint32_t period, uint32_t attack, uint32_t fade, uint32_t large, uint32_t small)
{
    SDL_HapticEffect effect;
    SDL_zero(effect);
    if (kind == 0) {
        effect.type = SDL_HAPTIC_CONSTANT; effect.constant.direction.type = SDL_HAPTIC_POLAR;
        effect.constant.direction.dir[0] = (Sint32)direction; effect.constant.length = ms;
        effect.constant.level = (Sint16)magnitude; effect.constant.attack_length = (Uint16)attack;
        effect.constant.fade_length = (Uint16)fade;
    } else if (kind == 1) {
        effect.type = SDL_HAPTIC_SINE; effect.periodic.direction.type = SDL_HAPTIC_POLAR;
        effect.periodic.direction.dir[0] = (Sint32)direction; effect.periodic.length = ms;
        effect.periodic.period = (Uint16)period; effect.periodic.magnitude = (Sint16)magnitude;
        effect.periodic.attack_length = (Uint16)attack; effect.periodic.fade_length = (Uint16)fade;
    } else if (kind == 2) {
        effect.type = SDL_HAPTIC_LEFTRIGHT; effect.leftright.length = ms;
        effect.leftright.large_magnitude = (Uint16)large; effect.leftright.small_magnitude = (Uint16)small;
    } else { SDL_SetError("Unsupported haptic effect kind"); return 0; }
    return SDL_HapticEffectSupported(device, &effect);
}

uint32_t idris_sdl3_hapticUpdateEffect(void * device, int64_t effectID, uint32_t kind, uint32_t ms, int64_t direction, int64_t magnitude, uint32_t period, uint32_t attack, uint32_t fade, uint32_t large, uint32_t small)
{
    SDL_HapticEffect effect;
    SDL_zero(effect);
    if (kind == 0) {
        effect.type = SDL_HAPTIC_CONSTANT; effect.constant.direction.type = SDL_HAPTIC_POLAR;
        effect.constant.direction.dir[0] = (Sint32)direction; effect.constant.length = ms;
        effect.constant.level = (Sint16)magnitude; effect.constant.attack_length = (Uint16)attack;
        effect.constant.fade_length = (Uint16)fade;
    } else if (kind == 1) {
        effect.type = SDL_HAPTIC_SINE; effect.periodic.direction.type = SDL_HAPTIC_POLAR;
        effect.periodic.direction.dir[0] = (Sint32)direction; effect.periodic.length = ms;
        effect.periodic.period = (Uint16)period; effect.periodic.magnitude = (Sint16)magnitude;
        effect.periodic.attack_length = (Uint16)attack; effect.periodic.fade_length = (Uint16)fade;
    } else if (kind == 2) {
        effect.type = SDL_HAPTIC_LEFTRIGHT; effect.leftright.length = ms;
        effect.leftright.large_magnitude = (Uint16)large; effect.leftright.small_magnitude = (Uint16)small;
    } else { SDL_SetError("Unsupported haptic effect kind"); return 0; }
    return SDL_UpdateHapticEffect(device, (SDL_HapticEffectID)effectID, &effect);
}

uint32_t idris_sdl3_hapticRunEffect(void * device, int64_t effectID, uint32_t iterations)
{
    return SDL_RunHapticEffect(device, (SDL_HapticEffectID)effectID, iterations);
}

uint32_t idris_sdl3_hapticStopEffect(void * device, int64_t effectID)
{
    return SDL_StopHapticEffect(device, (SDL_HapticEffectID)effectID);
}

uint32_t idris_sdl3_hapticStatusEffect(void * device, int64_t effectID)
{
    return SDL_GetHapticEffectStatus(device, (SDL_HapticEffectID)effectID);
}

void idris_sdl3_hapticDestroyEffect(void * device, int64_t effectID)
{
    SDL_DestroyHapticEffect(device, (SDL_HapticEffectID)effectID);
}

uint32_t idris_sdl3_audioFormat(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_AUDIO_U8;
    case 1: return SDL_AUDIO_S8;
    case 2: return SDL_AUDIO_S16LE;
    case 3: return SDL_AUDIO_S16BE;
    case 4: return SDL_AUDIO_S32LE;
    case 5: return SDL_AUDIO_S32BE;
    case 6: return SDL_AUDIO_F32LE;
    case 7: return SDL_AUDIO_F32BE;
    case 8: return SDL_AUDIO_S16;
    case 9: return SDL_AUDIO_S32;
    case 10: return SDL_AUDIO_F32;
    default: return SDL_AUDIO_UNKNOWN;
    }
}

uint32_t idris_sdl3_audioFormatBytes(uint32_t format)
{
    switch ((SDL_AudioFormat)format) {
    case SDL_AUDIO_U8: case SDL_AUDIO_S8: return 1;
    case SDL_AUDIO_S16LE: case SDL_AUDIO_S16BE: return 2;
    case SDL_AUDIO_S32LE: case SDL_AUDIO_S32BE:
    case SDL_AUDIO_F32LE: case SDL_AUDIO_F32BE: return 4;
    default: return 0;
    }
}

int64_t idris_sdl3_audioDriverCount(void)
{
    return SDL_GetNumAudioDrivers();
}

char * idris_sdl3_audioDriverName(uint32_t index)
{
    if (index > INT_MAX) { SDL_SetError("Invalid audio driver index"); return NULL; }
    return copy_string(SDL_GetAudioDriver((int)index));
}

char * idris_sdl3_currentAudioDriver(void)
{
    return copy_string(SDL_GetCurrentAudioDriver());
}

void * idris_sdl3_audioDeviceList(uint32_t recording)
{
    return recording ? SDL_GetAudioRecordingDevices(NULL) : SDL_GetAudioPlaybackDevices(NULL);
}

uint32_t idris_sdl3_audioDeviceCount(void * list)
{
    const SDL_AudioDeviceID *ids = list;
    uint32_t n = 0; while (ids[n]) ++n; return n;
}

uint64_t idris_sdl3_audioDeviceAt(void * list, uint32_t index)
{
    return ((const SDL_AudioDeviceID *)list)[index];
}

char * idris_sdl3_audioDeviceName(uint32_t id)
{
    return copy_string(SDL_GetAudioDeviceName(id));
}

uint32_t idris_sdl3_defaultAudioDevice(uint32_t recording)
{
    return recording ? SDL_AUDIO_DEVICE_DEFAULT_RECORDING : SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK;
}

void * idris_sdl3_audioDeviceFormat(uint32_t id)
{
    SDL_AudioSpec spec;
    int frames;
    if (!SDL_GetAudioDeviceFormat(id, &spec, &frames)) return NULL;
    return copy_ints4(spec.format, spec.channels, spec.freq, frames);
}

uint32_t idris_sdl3_openAudioDevice(uint32_t id)
{
    return SDL_OpenAudioDevice(id, NULL);
}

void idris_sdl3_closeAudioDevice(uint32_t id)
{
    SDL_CloseAudioDevice(id);
}

uint32_t idris_sdl3_pauseAudioDevice(uint32_t id)
{
    return SDL_PauseAudioDevice(id);
}

uint32_t idris_sdl3_resumeAudioDevice(uint32_t id)
{
    return SDL_ResumeAudioDevice(id);
}

int64_t idris_sdl3_audioDevicePaused(uint32_t id)
{
    SDL_ClearError();
    bool paused = SDL_AudioDevicePaused(id);
    return *SDL_GetError() ? -1 : paused;
}

double idris_sdl3_audioDeviceGain(uint32_t id)
{
    return SDL_GetAudioDeviceGain(id);
}

uint32_t idris_sdl3_setAudioDeviceGain(uint32_t id, double gain)
{
    if (!valid_float(gain) || gain < 0) return SDL_SetError("Invalid audio gain");
    return SDL_SetAudioDeviceGain(id, (float)gain);
}

void * idris_sdl3_createAudioStream(uint32_t srcformat, uint32_t srcchannels, uint32_t srcrate, uint32_t dstformat, uint32_t dstchannels, uint32_t dstrate)
{
    if (srcchannels == 0 || srcchannels > 8 || srcrate == 0 || srcrate > INT_MAX || !idris_sdl3_audioFormatBytes(srcformat) || dstchannels == 0 || dstchannels > 8 || dstrate == 0 || dstrate > INT_MAX || !idris_sdl3_audioFormatBytes(dstformat)) {
        SDL_SetError("Invalid audio specification"); return NULL;
    }
    SDL_AudioSpec src = { (SDL_AudioFormat)srcformat, (int)srcchannels, (int)srcrate };
    SDL_AudioSpec dst = { (SDL_AudioFormat)dstformat, (int)dstchannels, (int)dstrate };
    return SDL_CreateAudioStream(&src, &dst);
}

void * idris_sdl3_openAudioDeviceStream(uint32_t id, uint32_t appformat, uint32_t appchannels, uint32_t apprate)
{
    if (appchannels == 0 || appchannels > 8 || apprate == 0 || apprate > INT_MAX || !idris_sdl3_audioFormatBytes(appformat)) { SDL_SetError("Invalid audio specification"); return NULL; }
    SDL_AudioSpec spec = { (SDL_AudioFormat)appformat, (int)appchannels, (int)apprate };
    return SDL_OpenAudioDeviceStream(id, &spec, NULL, NULL);
}

void idris_sdl3_destroyAudioStream(void * stream)
{
    SDL_DestroyAudioStream(stream);
}

uint32_t idris_sdl3_bindAudioStream(uint32_t id, void * stream)
{
    return SDL_BindAudioStream(id, stream);
}

uint32_t idris_sdl3_audioStreamDevice(void * stream)
{
    return SDL_GetAudioStreamDevice(stream);
}

void * idris_sdl3_audioStreamFormats(void * stream)
{
    SDL_AudioSpec src, dst;
    if (!SDL_GetAudioStreamFormat(stream, &src, &dst)) return NULL;
    int64_t *s = SDL_malloc(6 * sizeof(*s));
    if (s) {
        s[0] = src.format; s[1] = src.channels; s[2] = src.freq;
        s[3] = dst.format; s[4] = dst.channels; s[5] = dst.freq;
    }
    return s;
}

uint32_t idris_sdl3_setAudioStreamFormats(void * stream, uint32_t srcformat, uint32_t srcchannels, uint32_t srcrate, uint32_t dstformat, uint32_t dstchannels, uint32_t dstrate)
{
    if (srcchannels == 0 || srcchannels > 8 || srcrate == 0 || srcrate > INT_MAX || !idris_sdl3_audioFormatBytes(srcformat) || dstchannels == 0 || dstchannels > 8 || dstrate == 0 || dstrate > INT_MAX || !idris_sdl3_audioFormatBytes(dstformat)) return SDL_SetError("Invalid audio specification");
    SDL_AudioSpec src = { (SDL_AudioFormat)srcformat, (int)srcchannels, (int)srcrate };
    SDL_AudioSpec dst = { (SDL_AudioFormat)dstformat, (int)dstchannels, (int)dstrate };
    return SDL_SetAudioStreamFormat(stream, &src, &dst);
}

int64_t idris_sdl3_audioStreamQueued(void * stream)
{
    return SDL_GetAudioStreamQueued(stream);
}

int64_t idris_sdl3_audioStreamAvailable(void * stream)
{
    return SDL_GetAudioStreamAvailable(stream);
}

uint32_t idris_sdl3_flushAudioStream(void * stream)
{
    return SDL_FlushAudioStream(stream);
}

uint32_t idris_sdl3_clearAudioStream(void * stream)
{
    return SDL_ClearAudioStream(stream);
}

uint32_t idris_sdl3_putAudioStreamData(void * stream, void * buffer, uint32_t len)
{
    if (len > INT_MAX) return SDL_SetError("Audio byte count exceeds native int");
    if (!len) return true;
    SDL_AudioSpec src;
    if (!SDL_GetAudioStreamFormat(stream, &src, NULL)) return false;
    uint32_t bytes = idris_sdl3_audioFormatBytes(src.format);
    if (!bytes || src.channels <= 0 || src.channels > 8 ||
        len % (bytes * (uint32_t)src.channels)) return SDL_SetError("Audio input must contain whole PCM frames");
    return SDL_PutAudioStreamData(stream, buffer, (int)len);
}

int64_t idris_sdl3_getAudioStreamData(void * stream, void * buffer, uint32_t len)
{
    if (len > INT_MAX) { SDL_SetError("Audio byte count exceeds native int"); return -1; }
    if (!len) return 0;
    return SDL_GetAudioStreamData(stream, buffer, (int)len);
}

double idris_sdl3_audioStreamGain(void * stream)
{
    return SDL_GetAudioStreamGain(stream);
}

uint32_t idris_sdl3_setAudioStreamGain(void * stream, double value)
{
    if (!valid_float(value) || value < 0) return SDL_SetError("Invalid stream gain");
    return SDL_SetAudioStreamGain(stream, (float)value);
}

double idris_sdl3_audioStreamFrequencyRatio(void * stream)
{
    return SDL_GetAudioStreamFrequencyRatio(stream);
}

uint32_t idris_sdl3_setAudioStreamFrequencyRatio(void * stream, double value)
{
    if (!(value >= 0.01 && value <= 100)) return SDL_SetError("Invalid stream frequencyratio");
    return SDL_SetAudioStreamFrequencyRatio(stream, (float)value);
}

void * idris_sdl3_loadWAV(const char * path)
{
    IdrisWAV *wav = SDL_calloc(1, sizeof(*wav));
    if (!wav) return NULL;
    if (!SDL_LoadWAV(path, &wav->spec, &wav->data, &wav->length)) {
        SDL_free(wav); return NULL;
    }
    return wav;
}

void idris_sdl3_destroyWAV(void * ptr)
{
    IdrisWAV *wav = ptr; SDL_free(wav->data); SDL_free(wav);
}

void * idris_sdl3_wavInfo(void * ptr)
{
    const IdrisWAV *wav = ptr;
    return copy_ints4(wav->spec.format, wav->spec.channels, wav->spec.freq, wav->length);
}

uint32_t idris_sdl3_copyWAV(void * ptr, void * buffer, uint64_t capacity)
{
    const IdrisWAV *wav = ptr;
    if (capacity < wav->length) return SDL_SetError("WAV destination is too small");
    if (wav->length) SDL_memcpy(buffer, wav->data, wav->length);
    return true;
}

uint32_t idris_sdl3_putWAV(void * stream, void * ptr)
{
    const IdrisWAV *wav = ptr;
    SDL_AudioSpec spec;
    if (!SDL_GetAudioStreamFormat(stream, &spec, NULL)) return false;
    if (spec.format != wav->spec.format || spec.channels != wav->spec.channels ||
        spec.freq != wav->spec.freq) return SDL_SetError("WAV format does not match stream input");
    return idris_sdl3_putAudioStreamData(stream, wav->data, wav->length);
}

uint32_t idris_sdl3_gpuShaderFormat(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_SHADERFORMAT_PRIVATE;
    case 1: return SDL_GPU_SHADERFORMAT_SPIRV;
    case 2: return SDL_GPU_SHADERFORMAT_DXBC;
    case 3: return SDL_GPU_SHADERFORMAT_DXIL;
    case 4: return SDL_GPU_SHADERFORMAT_MSL;
    case 5: return SDL_GPU_SHADERFORMAT_METALLIB;
    default: return 0;
    }
}

uint32_t idris_sdl3_gpuTextureFormat(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_TEXTUREFORMAT_A8_UNORM;
    case 1: return SDL_GPU_TEXTUREFORMAT_R8_UNORM;
    case 2: return SDL_GPU_TEXTUREFORMAT_R8G8_UNORM;
    case 3: return SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM;
    case 4: return SDL_GPU_TEXTUREFORMAT_R16_UNORM;
    case 5: return SDL_GPU_TEXTUREFORMAT_R16G16_UNORM;
    case 6: return SDL_GPU_TEXTUREFORMAT_R16G16B16A16_UNORM;
    case 7: return SDL_GPU_TEXTUREFORMAT_R10G10B10A2_UNORM;
    case 8: return SDL_GPU_TEXTUREFORMAT_B5G6R5_UNORM;
    case 9: return SDL_GPU_TEXTUREFORMAT_B5G5R5A1_UNORM;
    case 10: return SDL_GPU_TEXTUREFORMAT_B4G4R4A4_UNORM;
    case 11: return SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM;
    case 12: return SDL_GPU_TEXTUREFORMAT_BC1_RGBA_UNORM;
    case 13: return SDL_GPU_TEXTUREFORMAT_BC2_RGBA_UNORM;
    case 14: return SDL_GPU_TEXTUREFORMAT_BC3_RGBA_UNORM;
    case 15: return SDL_GPU_TEXTUREFORMAT_BC4_R_UNORM;
    case 16: return SDL_GPU_TEXTUREFORMAT_BC5_RG_UNORM;
    case 17: return SDL_GPU_TEXTUREFORMAT_BC7_RGBA_UNORM;
    case 18: return SDL_GPU_TEXTUREFORMAT_BC6H_RGB_FLOAT;
    case 19: return SDL_GPU_TEXTUREFORMAT_BC6H_RGB_UFLOAT;
    case 20: return SDL_GPU_TEXTUREFORMAT_R8_SNORM;
    case 21: return SDL_GPU_TEXTUREFORMAT_R8G8_SNORM;
    case 22: return SDL_GPU_TEXTUREFORMAT_R8G8B8A8_SNORM;
    case 23: return SDL_GPU_TEXTUREFORMAT_R16_SNORM;
    case 24: return SDL_GPU_TEXTUREFORMAT_R16G16_SNORM;
    case 25: return SDL_GPU_TEXTUREFORMAT_R16G16B16A16_SNORM;
    case 26: return SDL_GPU_TEXTUREFORMAT_R16_FLOAT;
    case 27: return SDL_GPU_TEXTUREFORMAT_R16G16_FLOAT;
    case 28: return SDL_GPU_TEXTUREFORMAT_R16G16B16A16_FLOAT;
    case 29: return SDL_GPU_TEXTUREFORMAT_R32_FLOAT;
    case 30: return SDL_GPU_TEXTUREFORMAT_R32G32_FLOAT;
    case 31: return SDL_GPU_TEXTUREFORMAT_R32G32B32A32_FLOAT;
    case 32: return SDL_GPU_TEXTUREFORMAT_R11G11B10_UFLOAT;
    case 33: return SDL_GPU_TEXTUREFORMAT_R8_UINT;
    case 34: return SDL_GPU_TEXTUREFORMAT_R8G8_UINT;
    case 35: return SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UINT;
    case 36: return SDL_GPU_TEXTUREFORMAT_R16_UINT;
    case 37: return SDL_GPU_TEXTUREFORMAT_R16G16_UINT;
    case 38: return SDL_GPU_TEXTUREFORMAT_R16G16B16A16_UINT;
    case 39: return SDL_GPU_TEXTUREFORMAT_R32_UINT;
    case 40: return SDL_GPU_TEXTUREFORMAT_R32G32_UINT;
    case 41: return SDL_GPU_TEXTUREFORMAT_R32G32B32A32_UINT;
    case 42: return SDL_GPU_TEXTUREFORMAT_R8_INT;
    case 43: return SDL_GPU_TEXTUREFORMAT_R8G8_INT;
    case 44: return SDL_GPU_TEXTUREFORMAT_R8G8B8A8_INT;
    case 45: return SDL_GPU_TEXTUREFORMAT_R16_INT;
    case 46: return SDL_GPU_TEXTUREFORMAT_R16G16_INT;
    case 47: return SDL_GPU_TEXTUREFORMAT_R16G16B16A16_INT;
    case 48: return SDL_GPU_TEXTUREFORMAT_R32_INT;
    case 49: return SDL_GPU_TEXTUREFORMAT_R32G32_INT;
    case 50: return SDL_GPU_TEXTUREFORMAT_R32G32B32A32_INT;
    case 51: return SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM_SRGB;
    case 52: return SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM_SRGB;
    case 53: return SDL_GPU_TEXTUREFORMAT_BC1_RGBA_UNORM_SRGB;
    case 54: return SDL_GPU_TEXTUREFORMAT_BC2_RGBA_UNORM_SRGB;
    case 55: return SDL_GPU_TEXTUREFORMAT_BC3_RGBA_UNORM_SRGB;
    case 56: return SDL_GPU_TEXTUREFORMAT_BC7_RGBA_UNORM_SRGB;
    case 57: return SDL_GPU_TEXTUREFORMAT_D16_UNORM;
    case 58: return SDL_GPU_TEXTUREFORMAT_D24_UNORM;
    case 59: return SDL_GPU_TEXTUREFORMAT_D32_FLOAT;
    case 60: return SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT;
    case 61: return SDL_GPU_TEXTUREFORMAT_D32_FLOAT_S8_UINT;
    case 62: return SDL_GPU_TEXTUREFORMAT_ASTC_4x4_UNORM;
    case 63: return SDL_GPU_TEXTUREFORMAT_ASTC_5x4_UNORM;
    case 64: return SDL_GPU_TEXTUREFORMAT_ASTC_5x5_UNORM;
    case 65: return SDL_GPU_TEXTUREFORMAT_ASTC_6x5_UNORM;
    case 66: return SDL_GPU_TEXTUREFORMAT_ASTC_6x6_UNORM;
    case 67: return SDL_GPU_TEXTUREFORMAT_ASTC_8x5_UNORM;
    case 68: return SDL_GPU_TEXTUREFORMAT_ASTC_8x6_UNORM;
    case 69: return SDL_GPU_TEXTUREFORMAT_ASTC_8x8_UNORM;
    case 70: return SDL_GPU_TEXTUREFORMAT_ASTC_10x5_UNORM;
    case 71: return SDL_GPU_TEXTUREFORMAT_ASTC_10x6_UNORM;
    case 72: return SDL_GPU_TEXTUREFORMAT_ASTC_10x8_UNORM;
    case 73: return SDL_GPU_TEXTUREFORMAT_ASTC_10x10_UNORM;
    case 74: return SDL_GPU_TEXTUREFORMAT_ASTC_12x10_UNORM;
    case 75: return SDL_GPU_TEXTUREFORMAT_ASTC_12x12_UNORM;
    case 76: return SDL_GPU_TEXTUREFORMAT_ASTC_4x4_UNORM_SRGB;
    case 77: return SDL_GPU_TEXTUREFORMAT_ASTC_5x4_UNORM_SRGB;
    case 78: return SDL_GPU_TEXTUREFORMAT_ASTC_5x5_UNORM_SRGB;
    case 79: return SDL_GPU_TEXTUREFORMAT_ASTC_6x5_UNORM_SRGB;
    case 80: return SDL_GPU_TEXTUREFORMAT_ASTC_6x6_UNORM_SRGB;
    case 81: return SDL_GPU_TEXTUREFORMAT_ASTC_8x5_UNORM_SRGB;
    case 82: return SDL_GPU_TEXTUREFORMAT_ASTC_8x6_UNORM_SRGB;
    case 83: return SDL_GPU_TEXTUREFORMAT_ASTC_8x8_UNORM_SRGB;
    case 84: return SDL_GPU_TEXTUREFORMAT_ASTC_10x5_UNORM_SRGB;
    case 85: return SDL_GPU_TEXTUREFORMAT_ASTC_10x6_UNORM_SRGB;
    case 86: return SDL_GPU_TEXTUREFORMAT_ASTC_10x8_UNORM_SRGB;
    case 87: return SDL_GPU_TEXTUREFORMAT_ASTC_10x10_UNORM_SRGB;
    case 88: return SDL_GPU_TEXTUREFORMAT_ASTC_12x10_UNORM_SRGB;
    case 89: return SDL_GPU_TEXTUREFORMAT_ASTC_12x12_UNORM_SRGB;
    case 90: return SDL_GPU_TEXTUREFORMAT_ASTC_4x4_FLOAT;
    case 91: return SDL_GPU_TEXTUREFORMAT_ASTC_5x4_FLOAT;
    case 92: return SDL_GPU_TEXTUREFORMAT_ASTC_5x5_FLOAT;
    case 93: return SDL_GPU_TEXTUREFORMAT_ASTC_6x5_FLOAT;
    case 94: return SDL_GPU_TEXTUREFORMAT_ASTC_6x6_FLOAT;
    case 95: return SDL_GPU_TEXTUREFORMAT_ASTC_8x5_FLOAT;
    case 96: return SDL_GPU_TEXTUREFORMAT_ASTC_8x6_FLOAT;
    case 97: return SDL_GPU_TEXTUREFORMAT_ASTC_8x8_FLOAT;
    case 98: return SDL_GPU_TEXTUREFORMAT_ASTC_10x5_FLOAT;
    case 99: return SDL_GPU_TEXTUREFORMAT_ASTC_10x6_FLOAT;
    case 100: return SDL_GPU_TEXTUREFORMAT_ASTC_10x8_FLOAT;
    case 101: return SDL_GPU_TEXTUREFORMAT_ASTC_10x10_FLOAT;
    case 102: return SDL_GPU_TEXTUREFORMAT_ASTC_12x10_FLOAT;
    case 103: return SDL_GPU_TEXTUREFORMAT_ASTC_12x12_FLOAT;
    default: return SDL_GPU_TEXTUREFORMAT_INVALID;
    }
}

uint32_t idris_sdl3_gpuTextureType(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_TEXTURETYPE_2D;
    case 1: return SDL_GPU_TEXTURETYPE_2D_ARRAY;
    case 2: return SDL_GPU_TEXTURETYPE_3D;
    case 3: return SDL_GPU_TEXTURETYPE_CUBE;
    case 4: return SDL_GPU_TEXTURETYPE_CUBE_ARRAY;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuTextureUsage(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_TEXTUREUSAGE_SAMPLER;
    case 1: return SDL_GPU_TEXTUREUSAGE_COLOR_TARGET;
    case 2: return SDL_GPU_TEXTUREUSAGE_DEPTH_STENCIL_TARGET;
    case 3: return SDL_GPU_TEXTUREUSAGE_GRAPHICS_STORAGE_READ;
    case 4: return SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_READ;
    case 5: return SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_WRITE;
    case 6: return SDL_GPU_TEXTUREUSAGE_COMPUTE_STORAGE_SIMULTANEOUS_READ_WRITE;
    default: return 0;
    }
}

uint32_t idris_sdl3_gpuSampleCount(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_SAMPLECOUNT_1;
    case 1: return SDL_GPU_SAMPLECOUNT_2;
    case 2: return SDL_GPU_SAMPLECOUNT_4;
    case 3: return SDL_GPU_SAMPLECOUNT_8;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuPresentMode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_PRESENTMODE_VSYNC;
    case 1: return SDL_GPU_PRESENTMODE_IMMEDIATE;
    case 2: return SDL_GPU_PRESENTMODE_MAILBOX;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuSwapchainComposition(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_SWAPCHAINCOMPOSITION_SDR;
    case 1: return SDL_GPU_SWAPCHAINCOMPOSITION_SDR_LINEAR;
    case 2: return SDL_GPU_SWAPCHAINCOMPOSITION_HDR_EXTENDED_LINEAR;
    case 3: return SDL_GPU_SWAPCHAINCOMPOSITION_HDR10_ST2084;
    default: return UINT32_MAX;
    }
}

int64_t idris_sdl3_gpuDriverCount(void)
{
    return SDL_GetNumGPUDrivers();
}

char * idris_sdl3_gpuDriverName(uint32_t index)
{
    if (index >= (uint32_t)SDL_GetNumGPUDrivers()) { SDL_SetError("Invalid GPU driver index"); return NULL; }
    return copy_string(SDL_GetGPUDriver((int)index));
}

uint32_t idris_sdl3_gpuSupportsShaderFormats(uint32_t formats, uint32_t automatic, const char * driver)
{
    return SDL_GPUSupportsShaderFormats(formats, automatic ? NULL : driver);
}

uint32_t idris_sdl3_gpuCreateConfigProperties(uint32_t formats, uint32_t automatic, const char * driver, uint32_t debug, uint32_t lowpower, uint32_t verbose, uint32_t clip, uint32_t depth, uint32_t indirect, uint32_t anisotropy)
{
    if (!formats) { SDL_SetError("At least one GPU shader format is required"); return 0; }
    SDL_PropertiesID props = SDL_CreateProperties();
    if (!props) return 0;
    if ((!automatic && !SDL_SetStringProperty(props, SDL_PROP_GPU_DEVICE_CREATE_NAME_STRING, driver)) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_DEBUGMODE_BOOLEAN, debug != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_PREFERLOWPOWER_BOOLEAN, lowpower != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_VERBOSE_BOOLEAN, verbose != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_FEATURE_CLIP_DISTANCE_BOOLEAN, clip != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_FEATURE_DEPTH_CLAMPING_BOOLEAN, depth != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_FEATURE_INDIRECT_DRAW_FIRST_INSTANCE_BOOLEAN, indirect != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_FEATURE_ANISOTROPY_BOOLEAN, anisotropy != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_SHADERS_PRIVATE_BOOLEAN, (formats & SDL_GPU_SHADERFORMAT_PRIVATE) != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_SHADERS_SPIRV_BOOLEAN, (formats & SDL_GPU_SHADERFORMAT_SPIRV) != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_SHADERS_DXBC_BOOLEAN, (formats & SDL_GPU_SHADERFORMAT_DXBC) != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_SHADERS_DXIL_BOOLEAN, (formats & SDL_GPU_SHADERFORMAT_DXIL) != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_SHADERS_MSL_BOOLEAN, (formats & SDL_GPU_SHADERFORMAT_MSL) != 0) ||
        !SDL_SetBooleanProperty(props, SDL_PROP_GPU_DEVICE_CREATE_SHADERS_METALLIB_BOOLEAN, (formats & SDL_GPU_SHADERFORMAT_METALLIB) != 0)) {
        SDL_DestroyProperties(props);
        return 0;
    }
    return props;
}

uint32_t idris_sdl3_gpuSupportsProperties(uint32_t props)
{
    return SDL_GPUSupportsProperties(props);
}

void * idris_sdl3_createGPUDevice(uint32_t formats, uint32_t debug, uint32_t automatic, const char * driver)
{
    return SDL_CreateGPUDevice(formats, debug != 0, automatic ? NULL : driver);
}

void * idris_sdl3_createGPUDeviceWithProperties(uint32_t props)
{
    return SDL_CreateGPUDeviceWithProperties(props);
}

void idris_sdl3_destroyGPUDevice(void * device)
{
    SDL_DestroyGPUDevice(device);
}

char * idris_sdl3_gpuDeviceDriver(void * device)
{
    return copy_string(SDL_GetGPUDeviceDriver(device));
}

uint32_t idris_sdl3_gpuDeviceShaderFormats(void * device)
{
    return SDL_GetGPUShaderFormats(device);
}

uint32_t idris_sdl3_gpuDeviceProperties(void * device)
{
    return SDL_GetGPUDeviceProperties(device);
}

char * idris_sdl3_gpuDevicePropertyKey(uint32_t tag)
{
    switch (tag) {
    case 0: return copy_string(SDL_PROP_GPU_DEVICE_NAME_STRING);
    case 1: return copy_string(SDL_PROP_GPU_DEVICE_DRIVER_NAME_STRING);
    case 2: return copy_string(SDL_PROP_GPU_DEVICE_DRIVER_VERSION_STRING);
    case 3: return copy_string(SDL_PROP_GPU_DEVICE_DRIVER_INFO_STRING);
    default: SDL_SetError("Invalid GPU device property tag"); return NULL;
    }
}

uint32_t idris_sdl3_gpuTextureSupportsFormat(void * device, uint32_t format, uint32_t kind, uint32_t usage)
{
    return SDL_GPUTextureSupportsFormat(device, (SDL_GPUTextureFormat)format, (SDL_GPUTextureType)kind, usage);
}

uint32_t idris_sdl3_gpuTextureSupportsSampleCount(void * device, uint32_t format, uint32_t samples)
{
    return SDL_GPUTextureSupportsSampleCount(device, (SDL_GPUTextureFormat)format, (SDL_GPUSampleCount)samples);
}

uint32_t idris_sdl3_gpuTextureTexelBlockSize(uint32_t format)
{
    return SDL_GPUTextureFormatTexelBlockSize((SDL_GPUTextureFormat)format);
}

uint32_t idris_sdl3_gpuTextureFormatFromPixelFormat(uint32_t format)
{
    return SDL_GetGPUTextureFormatFromPixelFormat((SDL_PixelFormat)format);
}

uint32_t idris_sdl3_pixelFormatFromGPUTextureFormat(uint32_t format)
{
    return SDL_GetPixelFormatFromGPUTextureFormat((SDL_GPUTextureFormat)format);
}

uint32_t idris_sdl3_claimGPUWindow(void * device, void * window)
{
    SDL_PropertiesID props = SDL_GetWindowProperties(window);
    if (!props) return false;
    if (SDL_GetPointerProperty(props, IDRIS_GPU_CLAIM_PROPERTY, NULL) || SDL_GetRenderer(window))
        return SDL_SetError("Window already has a managed GPU claim or renderer");
    if (!SDL_SetPointerProperty(props, IDRIS_GPU_CLAIM_PROPERTY, device)) return false;
    SDL_ClearError();
    if (!SDL_ClaimWindowForGPUDevice(device, window)) {
        SDL_ClearProperty(props, IDRIS_GPU_CLAIM_PROPERTY);
        return false;
    }
    return true;
}

void idris_sdl3_releaseGPUWindow(void * device, void * window)
{
    SDL_PropertiesID props = SDL_GetWindowProperties(window);
    if (props && SDL_GetPointerProperty(props, IDRIS_GPU_CLAIM_PROPERTY, NULL) == device) {
        SDL_ReleaseWindowFromGPUDevice(device, window);
        SDL_ClearProperty(props, IDRIS_GPU_CLAIM_PROPERTY);
    }
}

uint32_t idris_sdl3_gpuWindowSupportsPresentMode(void * device, void * window, uint32_t mode)
{
    return SDL_WindowSupportsGPUPresentMode(device, window, (SDL_GPUPresentMode)mode);
}

uint32_t idris_sdl3_gpuWindowSupportsComposition(void * device, void * window, uint32_t composition)
{
    return SDL_WindowSupportsGPUSwapchainComposition(device, window, (SDL_GPUSwapchainComposition)composition);
}

uint32_t idris_sdl3_setGPUSwapchainParameters(void * device, void * window, uint32_t composition, uint32_t mode)
{
    return SDL_SetGPUSwapchainParameters(device, window, (SDL_GPUSwapchainComposition)composition, (SDL_GPUPresentMode)mode);
}

uint32_t idris_sdl3_gpuSwapchainTextureFormat(void * device, void * window)
{
    return SDL_GetGPUSwapchainTextureFormat(device, window);
}

uint32_t idris_sdl3_setGPUAllowedFramesInFlight(void * device, uint32_t frames)
{
    if (frames < 1 || frames > 3) return SDL_SetError("GPU frames in flight must be 1 through 3");
    return SDL_SetGPUAllowedFramesInFlight(device, frames);
}

uint32_t idris_sdl3_waitForGPUIdle(void * device)
{
    return SDL_WaitForGPUIdle(device);
}

uint32_t idris_sdl3_waitForGPUSwapchain(void * device, void * window)
{
    return SDL_WaitForGPUSwapchain(device, window);
}

uint32_t idris_sdl3_gpuBufferUsage(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_BUFFERUSAGE_VERTEX;
    case 1: return SDL_GPU_BUFFERUSAGE_INDEX;
    case 2: return SDL_GPU_BUFFERUSAGE_INDIRECT;
    case 3: return SDL_GPU_BUFFERUSAGE_GRAPHICS_STORAGE_READ;
    case 4: return SDL_GPU_BUFFERUSAGE_COMPUTE_STORAGE_READ;
    case 5: return SDL_GPU_BUFFERUSAGE_COMPUTE_STORAGE_WRITE;
    default: return 0;
    }
}

uint32_t idris_sdl3_gpuTransferUsage(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD;
    case 1: return SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuFilter(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_FILTER_NEAREST;
    case 1: return SDL_GPU_FILTER_LINEAR;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuMipmapMode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_SAMPLERMIPMAPMODE_NEAREST;
    case 1: return SDL_GPU_SAMPLERMIPMAPMODE_LINEAR;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuAddressMode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_SAMPLERADDRESSMODE_REPEAT;
    case 1: return SDL_GPU_SAMPLERADDRESSMODE_MIRRORED_REPEAT;
    case 2: return SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuCompareOp(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_COMPAREOP_NEVER;
    case 1: return SDL_GPU_COMPAREOP_LESS;
    case 2: return SDL_GPU_COMPAREOP_EQUAL;
    case 3: return SDL_GPU_COMPAREOP_LESS_OR_EQUAL;
    case 4: return SDL_GPU_COMPAREOP_GREATER;
    case 5: return SDL_GPU_COMPAREOP_NOT_EQUAL;
    case 6: return SDL_GPU_COMPAREOP_GREATER_OR_EQUAL;
    case 7: return SDL_GPU_COMPAREOP_ALWAYS;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuPointerEqual(void * a, void * b)
{
    return a == b;
}

uint32_t idris_sdl3_gpuColorTexelBytes(uint32_t format)
{
    switch ((SDL_GPUTextureFormat)format) {
    case SDL_GPU_TEXTUREFORMAT_A8_UNORM:
    case SDL_GPU_TEXTUREFORMAT_R8_UNORM:
    case SDL_GPU_TEXTUREFORMAT_R8G8_UNORM:
    case SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM:
    case SDL_GPU_TEXTUREFORMAT_R16_UNORM:
    case SDL_GPU_TEXTUREFORMAT_R16G16_UNORM:
    case SDL_GPU_TEXTUREFORMAT_R16G16B16A16_UNORM:
    case SDL_GPU_TEXTUREFORMAT_R10G10B10A2_UNORM:
    case SDL_GPU_TEXTUREFORMAT_B5G6R5_UNORM:
    case SDL_GPU_TEXTUREFORMAT_B5G5R5A1_UNORM:
    case SDL_GPU_TEXTUREFORMAT_B4G4R4A4_UNORM:
    case SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM:
    case SDL_GPU_TEXTUREFORMAT_R8_SNORM:
    case SDL_GPU_TEXTUREFORMAT_R8G8_SNORM:
    case SDL_GPU_TEXTUREFORMAT_R8G8B8A8_SNORM:
    case SDL_GPU_TEXTUREFORMAT_R16_SNORM:
    case SDL_GPU_TEXTUREFORMAT_R16G16_SNORM:
    case SDL_GPU_TEXTUREFORMAT_R16G16B16A16_SNORM:
    case SDL_GPU_TEXTUREFORMAT_R16_FLOAT:
    case SDL_GPU_TEXTUREFORMAT_R16G16_FLOAT:
    case SDL_GPU_TEXTUREFORMAT_R16G16B16A16_FLOAT:
    case SDL_GPU_TEXTUREFORMAT_R32_FLOAT:
    case SDL_GPU_TEXTUREFORMAT_R32G32_FLOAT:
    case SDL_GPU_TEXTUREFORMAT_R32G32B32A32_FLOAT:
    case SDL_GPU_TEXTUREFORMAT_R11G11B10_UFLOAT:
    case SDL_GPU_TEXTUREFORMAT_R8_UINT:
    case SDL_GPU_TEXTUREFORMAT_R8G8_UINT:
    case SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UINT:
    case SDL_GPU_TEXTUREFORMAT_R16_UINT:
    case SDL_GPU_TEXTUREFORMAT_R16G16_UINT:
    case SDL_GPU_TEXTUREFORMAT_R16G16B16A16_UINT:
    case SDL_GPU_TEXTUREFORMAT_R32_UINT:
    case SDL_GPU_TEXTUREFORMAT_R32G32_UINT:
    case SDL_GPU_TEXTUREFORMAT_R32G32B32A32_UINT:
    case SDL_GPU_TEXTUREFORMAT_R8_INT:
    case SDL_GPU_TEXTUREFORMAT_R8G8_INT:
    case SDL_GPU_TEXTUREFORMAT_R8G8B8A8_INT:
    case SDL_GPU_TEXTUREFORMAT_R16_INT:
    case SDL_GPU_TEXTUREFORMAT_R16G16_INT:
    case SDL_GPU_TEXTUREFORMAT_R16G16B16A16_INT:
    case SDL_GPU_TEXTUREFORMAT_R32_INT:
    case SDL_GPU_TEXTUREFORMAT_R32G32_INT:
    case SDL_GPU_TEXTUREFORMAT_R32G32B32A32_INT:
    case SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM_SRGB:
    case SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM_SRGB:
        return SDL_GPUTextureFormatTexelBlockSize((SDL_GPUTextureFormat)format);
    default: return 0;
    }
}

void * idris_sdl3_createGPUBuffer(void * device, uint32_t usage, uint32_t size)
{
    if (!size || !usage || ((usage & SDL_GPU_BUFFERUSAGE_VERTEX) && (usage & SDL_GPU_BUFFERUSAGE_INDEX))) {
        SDL_SetError("Invalid GPU buffer size or usage"); return NULL;
    }
    SDL_GPUBufferCreateInfo info = { .usage = usage, .size = size };
    return SDL_CreateGPUBuffer(device, &info);
}

void idris_sdl3_releaseGPUBuffer(void * device, void * buffer)
{
    SDL_ReleaseGPUBuffer(device, buffer);
}

void * idris_sdl3_createGPUTransferBuffer(void * device, uint32_t usage, uint32_t size)
{
    if (!size || (usage != SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD && usage != SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD)) {
        SDL_SetError("Invalid GPU transfer buffer size or usage"); return NULL;
    }
    SDL_GPUTransferBufferCreateInfo info = { .usage = (SDL_GPUTransferBufferUsage)usage, .size = size };
    return SDL_CreateGPUTransferBuffer(device, &info);
}

void idris_sdl3_releaseGPUTransferBuffer(void * device, void * buffer)
{
    SDL_ReleaseGPUTransferBuffer(device, buffer);
}

uint32_t idris_sdl3_writeGPUTransferBuffer(void * device, void * transfer, void * bytes, uint32_t transfer_offset, uint32_t cpu_offset, uint32_t size)
{
    if (!SDL_WaitForGPUIdle(device)) return false;
    void *mapped = SDL_MapGPUTransferBuffer(device, transfer, false);
    if (!mapped) return false;
    SDL_memcpy((Uint8 *)mapped + transfer_offset, (const Uint8 *)bytes + cpu_offset, size);
    SDL_UnmapGPUTransferBuffer(device, transfer);
    return true;
}

uint32_t idris_sdl3_readGPUTransferBuffer(void * device, void * transfer, void * bytes, uint32_t transfer_offset, uint32_t cpu_offset, uint32_t size)
{
    if (!SDL_WaitForGPUIdle(device)) return false;
    void *mapped = SDL_MapGPUTransferBuffer(device, transfer, false);
    if (!mapped) return false;
    SDL_memcpy((Uint8 *)bytes + cpu_offset, (const Uint8 *)mapped + transfer_offset, size);
    SDL_UnmapGPUTransferBuffer(device, transfer);
    return true;
}

void * idris_sdl3_createGPUTexture(void * device, uint32_t kind, uint32_t format, uint32_t usage, uint32_t width, uint32_t height, uint32_t layers, uint32_t levels, uint32_t samples)
{
    SDL_GPUTextureCreateInfo info = {
        .type = (SDL_GPUTextureType)kind, .format = (SDL_GPUTextureFormat)format,
        .usage = usage, .width = width, .height = height,
        .layer_count_or_depth = layers, .num_levels = levels, .sample_count = (SDL_GPUSampleCount)samples
    };
    return SDL_CreateGPUTexture(device, &info);
}

void idris_sdl3_releaseGPUTexture(void * device, void * texture)
{
    SDL_ReleaseGPUTexture(device, texture);
}

void * idris_sdl3_createGPUSampler(void * device, uint32_t minfilter, uint32_t magfilter, uint32_t mipmap, uint32_t u, uint32_t v, uint32_t w, double bias, double anisotropy, uint32_t enable_aniso, uint32_t compare, uint32_t enable_compare, double minlod, double maxlod)
{
    if (!valid_float(bias) || !valid_float(anisotropy) || !valid_float(minlod) || !valid_float(maxlod) ||
        minlod < 0 || maxlod < minlod || (enable_aniso && (anisotropy < 1 || anisotropy > 16))) {
        SDL_SetError("Invalid GPU sampler parameters"); return NULL;
    }
    SDL_GPUSamplerCreateInfo info = {
        .min_filter = (SDL_GPUFilter)minfilter, .mag_filter = (SDL_GPUFilter)magfilter,
        .mipmap_mode = (SDL_GPUSamplerMipmapMode)mipmap,
        .address_mode_u = (SDL_GPUSamplerAddressMode)u, .address_mode_v = (SDL_GPUSamplerAddressMode)v,
        .address_mode_w = (SDL_GPUSamplerAddressMode)w, .mip_lod_bias = (float)bias,
        .max_anisotropy = (float)anisotropy, .enable_anisotropy = enable_aniso != 0,
        .compare_op = (SDL_GPUCompareOp)compare, .enable_compare = enable_compare != 0,
        .min_lod = (float)minlod, .max_lod = (float)maxlod
    };
    return SDL_CreateGPUSampler(device, &info);
}

void idris_sdl3_releaseGPUSampler(void * device, void * sampler)
{
    SDL_ReleaseGPUSampler(device, sampler);
}

uint32_t idris_sdl3_uploadGPUBuffer(void * device, void * transfer, uint32_t transfer_offset, void * buffer, uint32_t buffer_offset, uint32_t size)
{
    SDL_GPUCommandBuffer *cmd = NULL;
    SDL_GPUCopyPass *pass = gpu_begin_copy(device, &cmd);
    if (!pass) return false;
    SDL_GPUTransferBufferLocation transfer_location = { .transfer_buffer = transfer, .offset = transfer_offset };
    SDL_GPUBufferRegion region = { .buffer = buffer, .offset = buffer_offset, .size = size };
    SDL_UploadToGPUBuffer(pass, &transfer_location, &region, false);
    return gpu_finish_copy(device, cmd, pass);
}

uint32_t idris_sdl3_downloadGPUBuffer(void * device, void * transfer, uint32_t transfer_offset, void * buffer, uint32_t buffer_offset, uint32_t size)
{
    SDL_GPUCommandBuffer *cmd = NULL;
    SDL_GPUCopyPass *pass = gpu_begin_copy(device, &cmd);
    if (!pass) return false;
    SDL_GPUTransferBufferLocation transfer_location = { .transfer_buffer = transfer, .offset = transfer_offset };
    SDL_GPUBufferRegion region = { .buffer = buffer, .offset = buffer_offset, .size = size };
    SDL_DownloadFromGPUBuffer(pass, &region, &transfer_location);
    return gpu_finish_copy(device, cmd, pass);
}

uint32_t idris_sdl3_copyGPUBuffer(void * device, void * src, uint32_t src_offset, void * dst, uint32_t dst_offset, uint32_t size)
{
    SDL_GPUCommandBuffer *cmd = NULL;
    SDL_GPUCopyPass *pass = gpu_begin_copy(device, &cmd);
    if (!pass) return false;
    SDL_GPUBufferLocation source = { .buffer = src, .offset = src_offset };
    SDL_GPUBufferLocation destination = { .buffer = dst, .offset = dst_offset };
    SDL_CopyGPUBufferToBuffer(pass, &source, &destination, size, false);
    return gpu_finish_copy(device, cmd, pass);
}

uint32_t idris_sdl3_uploadGPUTexture(void * device, void * transfer, uint32_t offset, void * texture, uint32_t mip, uint32_t layer, uint32_t x, uint32_t y, uint32_t z, uint32_t w, uint32_t h, uint32_t d)
{
    SDL_GPUCommandBuffer *cmd = NULL;
    SDL_GPUCopyPass *pass = gpu_begin_copy(device, &cmd);
    if (!pass) return false;
    SDL_GPUTextureTransferInfo transfer_info = { .transfer_buffer = transfer, .offset = offset };
    SDL_GPUTextureRegion region = { .texture = texture, .mip_level = mip, .layer = layer,
        .x = x, .y = y, .z = z, .w = w, .h = h, .d = d };
    SDL_UploadToGPUTexture(pass, &transfer_info, &region, false);
    return gpu_finish_copy(device, cmd, pass);
}

uint32_t idris_sdl3_downloadGPUTexture(void * device, void * transfer, uint32_t offset, void * texture, uint32_t mip, uint32_t layer, uint32_t x, uint32_t y, uint32_t z, uint32_t w, uint32_t h, uint32_t d)
{
    SDL_GPUCommandBuffer *cmd = NULL;
    SDL_GPUCopyPass *pass = gpu_begin_copy(device, &cmd);
    if (!pass) return false;
    SDL_GPUTextureTransferInfo transfer_info = { .transfer_buffer = transfer, .offset = offset };
    SDL_GPUTextureRegion region = { .texture = texture, .mip_level = mip, .layer = layer,
        .x = x, .y = y, .z = z, .w = w, .h = h, .d = d };
    SDL_DownloadFromGPUTexture(pass, &region, &transfer_info);
    return gpu_finish_copy(device, cmd, pass);
}

uint32_t idris_sdl3_copyGPUTexture(void * device, void * src, uint32_t src_mip, uint32_t src_layer, void * dst, uint32_t dst_mip, uint32_t dst_layer, uint32_t w, uint32_t h, uint32_t d)
{
    SDL_GPUCommandBuffer *cmd = NULL;
    SDL_GPUCopyPass *pass = gpu_begin_copy(device, &cmd);
    if (!pass) return false;
    SDL_GPUTextureLocation source = { .texture = src, .mip_level = src_mip, .layer = src_layer };
    SDL_GPUTextureLocation destination = { .texture = dst, .mip_level = dst_mip, .layer = dst_layer };
    SDL_CopyGPUTextureToTexture(pass, &source, &destination, w, h, d, false);
    return gpu_finish_copy(device, cmd, pass);
}

uint32_t idris_sdl3_gpuShaderStage(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_SHADERSTAGE_VERTEX;
    case 1: return SDL_GPU_SHADERSTAGE_FRAGMENT;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuPrimitiveType(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_PRIMITIVETYPE_TRIANGLELIST;
    case 1: return SDL_GPU_PRIMITIVETYPE_TRIANGLESTRIP;
    case 2: return SDL_GPU_PRIMITIVETYPE_LINELIST;
    case 3: return SDL_GPU_PRIMITIVETYPE_LINESTRIP;
    case 4: return SDL_GPU_PRIMITIVETYPE_POINTLIST;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuVertexInputRate(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_VERTEXINPUTRATE_VERTEX;
    case 1: return SDL_GPU_VERTEXINPUTRATE_INSTANCE;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuVertexElementFormat(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_VERTEXELEMENTFORMAT_INT;
    case 1: return SDL_GPU_VERTEXELEMENTFORMAT_INT2;
    case 2: return SDL_GPU_VERTEXELEMENTFORMAT_INT3;
    case 3: return SDL_GPU_VERTEXELEMENTFORMAT_INT4;
    case 4: return SDL_GPU_VERTEXELEMENTFORMAT_UINT;
    case 5: return SDL_GPU_VERTEXELEMENTFORMAT_UINT2;
    case 6: return SDL_GPU_VERTEXELEMENTFORMAT_UINT3;
    case 7: return SDL_GPU_VERTEXELEMENTFORMAT_UINT4;
    case 8: return SDL_GPU_VERTEXELEMENTFORMAT_FLOAT;
    case 9: return SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2;
    case 10: return SDL_GPU_VERTEXELEMENTFORMAT_FLOAT3;
    case 11: return SDL_GPU_VERTEXELEMENTFORMAT_FLOAT4;
    case 12: return SDL_GPU_VERTEXELEMENTFORMAT_BYTE2;
    case 13: return SDL_GPU_VERTEXELEMENTFORMAT_BYTE4;
    case 14: return SDL_GPU_VERTEXELEMENTFORMAT_UBYTE2;
    case 15: return SDL_GPU_VERTEXELEMENTFORMAT_UBYTE4;
    case 16: return SDL_GPU_VERTEXELEMENTFORMAT_BYTE2_NORM;
    case 17: return SDL_GPU_VERTEXELEMENTFORMAT_BYTE4_NORM;
    case 18: return SDL_GPU_VERTEXELEMENTFORMAT_UBYTE2_NORM;
    case 19: return SDL_GPU_VERTEXELEMENTFORMAT_UBYTE4_NORM;
    case 20: return SDL_GPU_VERTEXELEMENTFORMAT_SHORT2;
    case 21: return SDL_GPU_VERTEXELEMENTFORMAT_SHORT4;
    case 22: return SDL_GPU_VERTEXELEMENTFORMAT_USHORT2;
    case 23: return SDL_GPU_VERTEXELEMENTFORMAT_USHORT4;
    case 24: return SDL_GPU_VERTEXELEMENTFORMAT_SHORT2_NORM;
    case 25: return SDL_GPU_VERTEXELEMENTFORMAT_SHORT4_NORM;
    case 26: return SDL_GPU_VERTEXELEMENTFORMAT_USHORT2_NORM;
    case 27: return SDL_GPU_VERTEXELEMENTFORMAT_USHORT4_NORM;
    case 28: return SDL_GPU_VERTEXELEMENTFORMAT_HALF2;
    case 29: return SDL_GPU_VERTEXELEMENTFORMAT_HALF4;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuFillMode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_FILLMODE_FILL;
    case 1: return SDL_GPU_FILLMODE_LINE;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuCullMode(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_CULLMODE_NONE;
    case 1: return SDL_GPU_CULLMODE_FRONT;
    case 2: return SDL_GPU_CULLMODE_BACK;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuFrontFace(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_FRONTFACE_COUNTER_CLOCKWISE;
    case 1: return SDL_GPU_FRONTFACE_CLOCKWISE;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuBlendFactor(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_BLENDFACTOR_ZERO;
    case 1: return SDL_GPU_BLENDFACTOR_ONE;
    case 2: return SDL_GPU_BLENDFACTOR_SRC_COLOR;
    case 3: return SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_COLOR;
    case 4: return SDL_GPU_BLENDFACTOR_DST_COLOR;
    case 5: return SDL_GPU_BLENDFACTOR_ONE_MINUS_DST_COLOR;
    case 6: return SDL_GPU_BLENDFACTOR_SRC_ALPHA;
    case 7: return SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA;
    case 8: return SDL_GPU_BLENDFACTOR_DST_ALPHA;
    case 9: return SDL_GPU_BLENDFACTOR_ONE_MINUS_DST_ALPHA;
    case 10: return SDL_GPU_BLENDFACTOR_CONSTANT_COLOR;
    case 11: return SDL_GPU_BLENDFACTOR_ONE_MINUS_CONSTANT_COLOR;
    case 12: return SDL_GPU_BLENDFACTOR_SRC_ALPHA_SATURATE;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuBlendOp(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_BLENDOP_ADD;
    case 1: return SDL_GPU_BLENDOP_SUBTRACT;
    case 2: return SDL_GPU_BLENDOP_REVERSE_SUBTRACT;
    case 3: return SDL_GPU_BLENDOP_MIN;
    case 4: return SDL_GPU_BLENDOP_MAX;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuColorComponent(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_COLORCOMPONENT_R;
    case 1: return SDL_GPU_COLORCOMPONENT_G;
    case 2: return SDL_GPU_COLORCOMPONENT_B;
    case 3: return SDL_GPU_COLORCOMPONENT_A;
    default: return 0;
    }
}

uint32_t idris_sdl3_gpuStencilOp(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_STENCILOP_KEEP;
    case 1: return SDL_GPU_STENCILOP_ZERO;
    case 2: return SDL_GPU_STENCILOP_REPLACE;
    case 3: return SDL_GPU_STENCILOP_INCREMENT_AND_CLAMP;
    case 4: return SDL_GPU_STENCILOP_DECREMENT_AND_CLAMP;
    case 5: return SDL_GPU_STENCILOP_INVERT;
    case 6: return SDL_GPU_STENCILOP_INCREMENT_AND_WRAP;
    case 7: return SDL_GPU_STENCILOP_DECREMENT_AND_WRAP;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuStencilFormat(uint32_t format)
{
    return format == SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT ||
           format == SDL_GPU_TEXTUREFORMAT_D32_FLOAT_S8_UINT;
}

void * idris_sdl3_createGPUShader(void * device, void * code, uint64_t size, const char * entrypoint, uint32_t format, uint32_t stage, uint32_t samplers, uint32_t textures, uint32_t buffers, uint32_t uniforms)
{
    if (!device || !code || !size || size > SIZE_MAX || !entrypoint || !*entrypoint ||
        !format || (format & (format - 1)) ||
        !(SDL_GetGPUShaderFormats(device) & format) ||
        (stage != SDL_GPU_SHADERSTAGE_VERTEX && stage != SDL_GPU_SHADERSTAGE_FRAGMENT) ||
        samplers > 16 || textures > 8 || buffers > 8 || uniforms > 4) {
        SDL_SetError("Invalid GPU shader creation parameters"); return NULL;
    }
    SDL_GPUShaderCreateInfo info = { .code_size = (size_t)size, .code = code,
        .entrypoint = entrypoint, .format = format, .stage = (SDL_GPUShaderStage)stage,
        .num_samplers = samplers, .num_storage_textures = textures,
        .num_storage_buffers = buffers, .num_uniform_buffers = uniforms };
    return SDL_CreateGPUShader(device, &info);
}

void idris_sdl3_releaseGPUShader(void * device, void * shader)
{
    SDL_ReleaseGPUShader(device, shader);
}

void * idris_sdl3_newGPUPipelineInfo(void)
{
    IdrisGPUPipelineInfo *p = SDL_calloc(1, sizeof(*p));
    if (!p) return NULL;
    p->info.vertex_input_state.vertex_buffer_descriptions = p->buffers;
    p->info.vertex_input_state.vertex_attributes = p->attributes;
    p->info.target_info.color_target_descriptions = p->colors;
    return p;
}

uint32_t idris_sdl3_gpuPipelineAddVertexBuffer(void * ptr, uint32_t slot, uint32_t pitch, uint32_t rate)
{
    IdrisGPUPipelineInfo *p = ptr;
    Uint32 n = p->info.vertex_input_state.num_vertex_buffers;
    if (n >= 16 || slot >= 16 || !pitch)
        return SDL_SetError("Invalid GPU vertex buffer description");
    for (Uint32 i = 0; i < n; ++i)
        if (p->buffers[i].slot == slot) return SDL_SetError("Duplicate GPU vertex buffer slot");
    p->buffers[n] = (SDL_GPUVertexBufferDescription){ .slot = slot, .pitch = pitch,
        .input_rate = (SDL_GPUVertexInputRate)rate };
    p->info.vertex_input_state.num_vertex_buffers++;
    return true;
}

uint32_t idris_sdl3_gpuPipelineAddAttribute(void * ptr, uint32_t location, uint32_t slot, uint32_t format, uint32_t offset)
{
    IdrisGPUPipelineInfo *p = ptr;
    Uint32 n = p->info.vertex_input_state.num_vertex_attributes;
    if (n >= 16 || location >= 16 || slot >= 16)
        return SDL_SetError("Invalid GPU vertex attribute");
    bool found = false;
    for (Uint32 i = 0; i < p->info.vertex_input_state.num_vertex_buffers; ++i)
        if (p->buffers[i].slot == slot && offset < p->buffers[i].pitch) found = true;
    if (!found) return SDL_SetError("GPU attribute references a missing buffer or invalid offset");
    for (Uint32 i = 0; i < n; ++i)
        if (p->attributes[i].location == location) return SDL_SetError("Duplicate GPU vertex attribute location");
    p->attributes[n] = (SDL_GPUVertexAttribute){ .location = location, .buffer_slot = slot,
        .format = (SDL_GPUVertexElementFormat)format, .offset = offset };
    p->info.vertex_input_state.num_vertex_attributes++;
    return true;
}

uint32_t idris_sdl3_gpuPipelineAddColorTarget(void * ptr, uint32_t format, uint32_t sc, uint32_t dc, uint32_t cop, uint32_t sa, uint32_t da, uint32_t aop, uint32_t blend, uint32_t mask, uint32_t enable_mask)
{
    IdrisGPUPipelineInfo *p = ptr;
    Uint32 n = p->info.target_info.num_color_targets;
    if (n >= 4 || !format || mask > 15)
        return SDL_SetError("Invalid GPU color target");
    p->colors[n] = (SDL_GPUColorTargetDescription){ .format = (SDL_GPUTextureFormat)format,
        .blend_state = { .src_color_blendfactor = (SDL_GPUBlendFactor)sc,
            .dst_color_blendfactor = (SDL_GPUBlendFactor)dc, .color_blend_op = (SDL_GPUBlendOp)cop,
            .src_alpha_blendfactor = (SDL_GPUBlendFactor)sa, .dst_alpha_blendfactor = (SDL_GPUBlendFactor)da,
            .alpha_blend_op = (SDL_GPUBlendOp)aop, .enable_blend = blend != 0,
            .color_write_mask = (SDL_GPUColorComponentFlags)mask, .enable_color_write_mask = enable_mask != 0 } };
    p->info.target_info.num_color_targets++;
    return true;
}

uint32_t idris_sdl3_gpuPipelineRasterizer(void * ptr, uint32_t primitive, uint32_t fill, uint32_t cull, uint32_t face, double constant_bias, double clamp, double slope, uint32_t bias, uint32_t clip)
{
    IdrisGPUPipelineInfo *p = ptr;
    if (!valid_float(constant_bias) || !valid_float(clamp) || !valid_float(slope))
        return SDL_SetError("Invalid GPU depth bias");
    p->info.primitive_type = (SDL_GPUPrimitiveType)primitive;
    p->info.rasterizer_state = (SDL_GPURasterizerState){ .fill_mode = (SDL_GPUFillMode)fill,
        .cull_mode = (SDL_GPUCullMode)cull, .front_face = (SDL_GPUFrontFace)face,
        .depth_bias_constant_factor = (float)constant_bias, .depth_bias_clamp = (float)clamp,
        .depth_bias_slope_factor = (float)slope, .enable_depth_bias = bias != 0, .enable_depth_clip = clip != 0 };
    return true;
}

void idris_sdl3_gpuPipelineMultisample(void * ptr, uint32_t samples, uint32_t alpha)
{
    IdrisGPUPipelineInfo *p = ptr;
    p->info.multisample_state = (SDL_GPUMultisampleState){ .sample_count = (SDL_GPUSampleCount)samples,
        .enable_alpha_to_coverage = alpha != 0 };
}

uint32_t idris_sdl3_gpuPipelineDepthStencil(void * ptr, uint32_t format, uint32_t has_depth, uint32_t compare, uint32_t test, uint32_t write, uint32_t stencil, uint8_t compare_mask, uint8_t write_mask)
{
    IdrisGPUPipelineInfo *p = ptr;
    if ((!has_depth && (test || write || stencil)) || (write && !test) ||
        (stencil && !idris_sdl3_gpuStencilFormat(format)))
        return SDL_SetError("Invalid GPU depth/stencil state");
    p->info.target_info.has_depth_stencil_target = has_depth != 0;
    p->info.target_info.depth_stencil_format = (SDL_GPUTextureFormat)format;
    p->info.depth_stencil_state = (SDL_GPUDepthStencilState){ .compare_op = (SDL_GPUCompareOp)compare,
        .enable_depth_test = test != 0, .enable_depth_write = write != 0,
        .enable_stencil_test = stencil != 0, .compare_mask = compare_mask, .write_mask = write_mask };
    return true;
}

void idris_sdl3_gpuPipelineStencilFace(void * ptr, uint32_t front, uint32_t fail, uint32_t pass, uint32_t depth_fail, uint32_t compare)
{
    IdrisGPUPipelineInfo *p = ptr;
    SDL_GPUStencilOpState state = { .fail_op = (SDL_GPUStencilOp)fail, .pass_op = (SDL_GPUStencilOp)pass,
        .depth_fail_op = (SDL_GPUStencilOp)depth_fail, .compare_op = (SDL_GPUCompareOp)compare };
    if (front) p->info.depth_stencil_state.front_stencil_state = state;
    else p->info.depth_stencil_state.back_stencil_state = state;
}

void * idris_sdl3_createGPUGraphicsPipeline(void * device, void * vertex, void * fragment, void * ptr)
{
    IdrisGPUPipelineInfo *p = ptr;
    p->info.vertex_shader = vertex;
    p->info.fragment_shader = fragment;
    SDL_GPUGraphicsPipeline *pipeline = SDL_CreateGPUGraphicsPipeline(device, &p->info);
    p->info.vertex_shader = NULL;
    p->info.fragment_shader = NULL;
    return pipeline;
}

void idris_sdl3_releaseGPUGraphicsPipeline(void * device, void * pipeline)
{
    SDL_ReleaseGPUGraphicsPipeline(device, pipeline);
}

uint32_t idris_sdl3_gpuLoadOp(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_LOADOP_LOAD;
    case 1: return SDL_GPU_LOADOP_CLEAR;
    case 2: return SDL_GPU_LOADOP_DONT_CARE;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuStoreOp(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_STOREOP_STORE;
    case 1: return SDL_GPU_STOREOP_DONT_CARE;
    case 2: return SDL_GPU_STOREOP_RESOLVE;
    case 3: return SDL_GPU_STOREOP_RESOLVE_AND_STORE;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_gpuIndexElementSize(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_GPU_INDEXELEMENTSIZE_16BIT;
    case 1: return SDL_GPU_INDEXELEMENTSIZE_32BIT;
    default: return UINT32_MAX;
    }
}

void * idris_sdl3_acquireGPUCommandBuffer(void * device)
{
    return SDL_AcquireGPUCommandBuffer(device);
}

uint32_t idris_sdl3_cancelGPUCommandBuffer(void * cmd)
{
    return SDL_CancelGPUCommandBuffer(cmd);
}

void * idris_sdl3_submitGPUCommandBufferFence(void * cmd)
{
    return SDL_SubmitGPUCommandBufferAndAcquireFence(cmd);
}

uint32_t idris_sdl3_queryGPUFence(void * device, void * fence)
{
    return SDL_QueryGPUFence(device, fence);
}

uint32_t idris_sdl3_waitGPUFence(void * device, void * fence)
{
    SDL_GPUFence *f = fence;
    return SDL_WaitForGPUFences(device, true, &f, 1);
}

void idris_sdl3_releaseGPUFence(void * device, void * fence)
{
    SDL_ReleaseGPUFence(device, fence);
}

void * idris_sdl3_acquireGPUFrame(void * cmd, void * window, uint32_t wait)
{
    IdrisGPUFrame *frame = SDL_calloc(1, sizeof(*frame));
    if (!frame) return NULL;
    bool ok = wait ? SDL_WaitAndAcquireGPUSwapchainTexture(cmd, window, &frame->texture, &frame->width, &frame->height) :
        SDL_AcquireGPUSwapchainTexture(cmd, window, &frame->texture, &frame->width, &frame->height);
    if (!ok) { SDL_free(frame); return NULL; }
    return frame;
}

void * idris_sdl3_gpuFrameTexture(void * frame)
{
    return ((IdrisGPUFrame *)frame)->texture;
}

uint32_t idris_sdl3_gpuFrameWidth(void * frame)
{
    return ((IdrisGPUFrame *)frame)->width;
}

uint32_t idris_sdl3_gpuFrameHeight(void * frame)
{
    return ((IdrisGPUFrame *)frame)->height;
}

void * idris_sdl3_newGPURenderInfo(void)
{
    return SDL_calloc(1, sizeof(IdrisGPURenderInfo));
}

uint32_t idris_sdl3_gpuRenderAddColor(void * ptr, void * texture, double r, double g, double b, double a, uint32_t load, uint32_t store, void * resolve)
{
    IdrisGPURenderInfo *p = ptr;
    if (p->count >= 4 || !texture || !valid_float(r) || !valid_float(g) || !valid_float(b) || !valid_float(a))
        return SDL_SetError("Invalid GPU color attachment or clear value");
    SDL_GPUColorTargetInfo *target = &p->colors[p->count++];
    *target = (SDL_GPUColorTargetInfo){ .texture = texture,
        .clear_color = {(float)r, (float)g, (float)b, (float)a},
        .load_op = (SDL_GPULoadOp)load, .store_op = (SDL_GPUStoreOp)store };
    if (store == SDL_GPU_STOREOP_RESOLVE || store == SDL_GPU_STOREOP_RESOLVE_AND_STORE)
        target->resolve_texture = resolve;
    return true;
}

uint32_t idris_sdl3_gpuRenderSetDepth(void * ptr, void * texture, double depth, uint8_t stencil, uint32_t depth_load, uint32_t depth_store, uint32_t stencil_load, uint32_t stencil_store)
{
    IdrisGPURenderInfo *p = ptr;
    if (!texture || !valid_float(depth) || depth < 0 || depth > 1)
        return SDL_SetError("Invalid GPU depth attachment or clear depth");
    p->has_depth = true;
    p->depth = (SDL_GPUDepthStencilTargetInfo){ .texture = texture,
        .clear_depth = (float)depth, .clear_stencil = stencil,
        .load_op = (SDL_GPULoadOp)depth_load, .store_op = (SDL_GPUStoreOp)depth_store,
        .stencil_load_op = (SDL_GPULoadOp)stencil_load, .stencil_store_op = (SDL_GPUStoreOp)stencil_store };
    return true;
}

void * idris_sdl3_beginGPURenderPass(void * cmd, void * ptr)
{
    IdrisGPURenderInfo *p = ptr;
    return SDL_BeginGPURenderPass(cmd, p->count ? p->colors : NULL, p->count,
        p->has_depth ? &p->depth : NULL);
}

void idris_sdl3_endGPURenderPass(void * pass)
{
    SDL_EndGPURenderPass(pass);
}

void idris_sdl3_bindGPUGraphicsPipeline(void * pass, void * pipeline)
{
    SDL_BindGPUGraphicsPipeline(pass, pipeline);
}

void idris_sdl3_bindGPUVertexBuffer(void * pass, uint32_t slot, void * buffer, uint32_t offset)
{
    SDL_GPUBufferBinding b = { .buffer = buffer, .offset = offset };
    SDL_BindGPUVertexBuffers(pass, slot, &b, 1);
}

void idris_sdl3_bindGPUIndexBuffer(void * pass, void * buffer, uint32_t offset, uint32_t size)
{
    SDL_GPUBufferBinding b = { .buffer = buffer, .offset = offset };
    SDL_BindGPUIndexBuffer(pass, &b, (SDL_GPUIndexElementSize)size);
}

void idris_sdl3_bindGPUSampler(void * pass, uint32_t stage, uint32_t slot, void * texture, void * sampler)
{
    SDL_GPUTextureSamplerBinding b = { .texture = texture, .sampler = sampler };
    if (stage == 0) SDL_BindGPUVertexSamplers(pass, slot, &b, 1);
    else SDL_BindGPUFragmentSamplers(pass, slot, &b, 1);
}

void idris_sdl3_bindGPUStorageTexture(void * pass, uint32_t stage, uint32_t slot, void * texture)
{
    SDL_GPUTexture *t = texture;
    if (stage == 0) SDL_BindGPUVertexStorageTextures(pass, slot, &t, 1);
    else SDL_BindGPUFragmentStorageTextures(pass, slot, &t, 1);
}

void idris_sdl3_bindGPUStorageBuffer(void * pass, uint32_t stage, uint32_t slot, void * buffer)
{
    SDL_GPUBuffer *b = buffer;
    if (stage == 0) SDL_BindGPUVertexStorageBuffers(pass, slot, &b, 1);
    else SDL_BindGPUFragmentStorageBuffers(pass, slot, &b, 1);
}

void idris_sdl3_pushGPUUniformData(void * cmd, uint32_t stage, uint32_t slot, void * bytes, uint32_t offset, uint32_t size)
{
    const Uint8 *data = (const Uint8 *)bytes + offset;
    if (stage == 0) SDL_PushGPUVertexUniformData(cmd, slot, data, size);
    else SDL_PushGPUFragmentUniformData(cmd, slot, data, size);
}

uint32_t idris_sdl3_setGPUViewport(void * pass, double x, double y, double w, double h, double min_depth, double max_depth)
{
    if (!valid_rect(x, y, w, h) || (float)w <= 0 || (float)h <= 0 || !valid_float(min_depth) ||
        !valid_float(max_depth) || min_depth < 0 || max_depth > 1 || min_depth > max_depth)
        return SDL_SetError("Invalid GPU viewport");
    SDL_GPUViewport viewport = { .x = (float)x, .y = (float)y, .w = (float)w, .h = (float)h,
        .min_depth = (float)min_depth, .max_depth = (float)max_depth };
    SDL_SetGPUViewport(pass, &viewport);
    return true;
}

uint32_t idris_sdl3_setGPUScissor(void * pass, int64_t x, int64_t y, int64_t w, int64_t h)
{
    if (x < 0 || y < 0 || w < 0 || h < 0 || x > INT_MAX || y > INT_MAX ||
        w > INT_MAX || h > INT_MAX || x+w > INT_MAX || y+h > INT_MAX)
        return SDL_SetError("Invalid GPU scissor rectangle");
    SDL_Rect r = { (int)x, (int)y, (int)w, (int)h };
    SDL_SetGPUScissor(pass, &r);
    return true;
}

uint32_t idris_sdl3_setGPUBlendConstants(void * pass, double r, double g, double b, double a)
{
    if (!valid_float(r) || !valid_float(g) || !valid_float(b) || !valid_float(a) ||
        r < 0 || r > 1 || g < 0 || g > 1 || b < 0 || b > 1 || a < 0 || a > 1)
        return SDL_SetError("Invalid GPU blend constants");
    SDL_FColor color = {(float)r, (float)g, (float)b, (float)a};
    SDL_SetGPUBlendConstants(pass, color);
    return true;
}

void idris_sdl3_setGPUStencilReference(void * pass, uint8_t reference)
{
    SDL_SetGPUStencilReference(pass, reference);
}

void idris_sdl3_drawGPUPrimitives(void * pass, uint32_t vertices, uint32_t instances, uint32_t first_vertex, uint32_t first_instance)
{
    SDL_DrawGPUPrimitives(pass, vertices, instances, first_vertex, first_instance);
}

void idris_sdl3_drawGPUIndexedPrimitives(void * pass, uint32_t indices, uint32_t instances, uint32_t first_index, int64_t vertex_offset, uint32_t first_instance)
{
    SDL_DrawGPUIndexedPrimitives(pass, indices, instances, first_index, (Sint32)vertex_offset, first_instance);
}

void * idris_sdl3_createGPUComputePipeline(void * device, void * code, uint64_t size, const char * entrypoint, uint32_t format, uint32_t samplers, uint32_t ro_textures, uint32_t ro_buffers, uint32_t rw_textures, uint32_t rw_buffers, uint32_t uniforms, uint32_t x, uint32_t y, uint32_t z)
{
    if (!device || !code || !size || size > SIZE_MAX || !entrypoint || !*entrypoint ||
        !format || (format & (format - 1)) || !(SDL_GetGPUShaderFormats(device) & format) ||
        samplers > 16 || ro_textures > 8 || ro_buffers > 8 || rw_textures > 8 ||
        rw_buffers > 8 || uniforms > 4 || !x || !y || !z ||
        x > 1024 || y > 1024 || z > 64 || (Uint64)x * y * z > 1024) {
        SDL_SetError("Invalid GPU compute pipeline parameters"); return NULL;
    }
    SDL_GPUComputePipelineCreateInfo info = { .code_size = (size_t)size, .code = code,
        .entrypoint = entrypoint, .format = format, .num_samplers = samplers,
        .num_readonly_storage_textures = ro_textures, .num_readonly_storage_buffers = ro_buffers,
        .num_readwrite_storage_textures = rw_textures, .num_readwrite_storage_buffers = rw_buffers,
        .num_uniform_buffers = uniforms, .threadcount_x = x, .threadcount_y = y, .threadcount_z = z };
    return SDL_CreateGPUComputePipeline(device, &info);
}

void idris_sdl3_releaseGPUComputePipeline(void * device, void * pipeline)
{
    SDL_ReleaseGPUComputePipeline(device, pipeline);
}

void * idris_sdl3_newGPUComputeInfo(void)
{
    return SDL_calloc(1, sizeof(IdrisGPUComputeInfo));
}

uint32_t idris_sdl3_gpuComputeAddTexture(void * ptr, void * texture, uint32_t mip, uint32_t layer, uint32_t cycle)
{
    IdrisGPUComputeInfo *p = ptr;
    if (!p || !texture || p->texture_count >= 8) return SDL_SetError("Invalid compute texture binding");
    p->textures[p->texture_count++] = (SDL_GPUStorageTextureReadWriteBinding){
        .texture = texture, .mip_level = mip, .layer = layer, .cycle = cycle != 0 };
    return true;
}

uint32_t idris_sdl3_gpuComputeAddBuffer(void * ptr, void * buffer, uint32_t cycle)
{
    IdrisGPUComputeInfo *p = ptr;
    if (!p || !buffer || p->buffer_count >= 8) return SDL_SetError("Invalid compute buffer binding");
    p->buffers[p->buffer_count++] = (SDL_GPUStorageBufferReadWriteBinding){ .buffer = buffer, .cycle = cycle != 0 };
    return true;
}

void * idris_sdl3_beginGPUComputePass(void * cmd, void * ptr)
{
    IdrisGPUComputeInfo *p = ptr;
    return SDL_BeginGPUComputePass(cmd, p->texture_count ? p->textures : NULL, p->texture_count,
        p->buffer_count ? p->buffers : NULL, p->buffer_count);
}

void idris_sdl3_endGPUComputePass(void * pass)
{
    SDL_EndGPUComputePass(pass);
}

void idris_sdl3_bindGPUComputePipeline(void * pass, void * pipeline)
{
    SDL_BindGPUComputePipeline(pass, pipeline);
}

void idris_sdl3_bindGPUComputeSampler(void * pass, uint32_t slot, void * texture, void * sampler)
{
    SDL_GPUTextureSamplerBinding binding = { .texture = texture, .sampler = sampler };
    SDL_BindGPUComputeSamplers(pass, slot, &binding, 1);
}

void idris_sdl3_bindGPUComputeStorageTexture(void * pass, uint32_t slot, void * texture)
{
    SDL_GPUTexture *t = texture;
    SDL_BindGPUComputeStorageTextures(pass, slot, &t, 1);
}

void idris_sdl3_bindGPUComputeStorageBuffer(void * pass, uint32_t slot, void * buffer)
{
    SDL_GPUBuffer *b = buffer;
    SDL_BindGPUComputeStorageBuffers(pass, slot, &b, 1);
}

void idris_sdl3_pushGPUComputeUniformData(void * cmd, uint32_t slot, void * bytes, uint32_t offset, uint32_t size)
{
    SDL_PushGPUComputeUniformData(cmd, slot, (const Uint8 *)bytes + offset, size);
}

void idris_sdl3_dispatchGPUCompute(void * pass, uint32_t x, uint32_t y, uint32_t z)
{
    SDL_DispatchGPUCompute(pass, x, y, z);
}

void idris_sdl3_dispatchGPUComputeIndirect(void * pass, void * buffer, uint32_t offset)
{
    SDL_DispatchGPUComputeIndirect(pass, buffer, offset);
}

void * idris_sdl3_ioFromFile(const char * path, uint32_t mode)
{
    const char *modes[] = { "rb", "wb", "ab", "r+b", "w+b", "a+b" };
    if (!path || !*path || mode >= SDL_arraysize(modes)) {
        SDL_SetError("Invalid file path or stream mode"); return NULL;
    }
    return SDL_IOFromFile(path, modes[mode]);
}

void * idris_sdl3_ioFromMemory(void * ptr, uint64_t size, uint32_t readonly)
{
    if (!ptr || !size || size > SIZE_MAX || size > INT64_MAX) {
        SDL_SetError("Invalid fixed memory stream size"); return NULL;
    }
    return readonly ? SDL_IOFromConstMem(ptr, (size_t)size) : SDL_IOFromMem(ptr, (size_t)size);
}

void * idris_sdl3_ioFromDynamicMemory(void)
{
    return SDL_IOFromDynamicMem();
}

uint32_t idris_sdl3_ioClose(void * stream)
{
    return SDL_CloseIO(stream);
}

uint32_t idris_sdl3_ioFlush(void * stream)
{
    return SDL_FlushIO(stream);
}

int64_t idris_sdl3_ioSize(void * stream)
{
    return SDL_GetIOSize(stream);
}

int64_t idris_sdl3_ioTell(void * stream)
{
    return SDL_TellIO(stream);
}

int64_t idris_sdl3_ioSeek(void * stream, int64_t offset, uint32_t whence)
{
    SDL_IOWhence w;
    switch (whence) {
    case 0: w = SDL_IO_SEEK_SET; break;
    case 1: w = SDL_IO_SEEK_CUR; break;
    case 2: w = SDL_IO_SEEK_END; break;
    default: SDL_SetError("Invalid seek origin"); return -1;
    }
    /* Avoid overflow in relative positions, including memory stream backends. */
    if (offset > 0 && w != SDL_IO_SEEK_SET) {
        Sint64 base = w == SDL_IO_SEEK_CUR ? SDL_TellIO(stream) : SDL_GetIOSize(stream);
        if (base < 0) return -1;
        if (base > INT64_MAX - offset) {
            SDL_SetError("Relative stream seek exceeds Sint64"); return -1;
        }
    }
    return SDL_SeekIO(stream, offset, w);
}

uint32_t idris_sdl3_ioStatus(void * stream)
{
    switch (SDL_GetIOStatus(stream)) {
    case SDL_IO_STATUS_READY: return 0;
    case SDL_IO_STATUS_ERROR: return 1;
    case SDL_IO_STATUS_EOF: return 2;
    case SDL_IO_STATUS_NOT_READY: return 3;
    case SDL_IO_STATUS_READONLY: return 4;
    case SDL_IO_STATUS_WRITEONLY: return 5;
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_ioSameMemory(void * a, void * b)
{
    return a == b;
}

uint64_t idris_sdl3_ioRead(void * stream, void * bytes, uint64_t capacity, uint64_t offset, uint64_t size)
{
    if (!stream || !bytes || capacity > SIZE_MAX || offset > capacity || size > capacity - offset) {
        SDL_SetError("Invalid stream byte range"); return 0;
    }
    if (!size) return 0;
    return SDL_ReadIO(stream, (Uint8 *)bytes + (size_t)offset, (size_t)size);
}

uint64_t idris_sdl3_ioWrite(void * stream, void * bytes, uint64_t capacity, uint64_t offset, uint64_t size)
{
    if (!stream || !bytes || capacity > SIZE_MAX || offset > capacity || size > capacity - offset) {
        SDL_SetError("Invalid stream byte range"); return 0;
    }
    if (!size) return 0;
    return SDL_WriteIO(stream, (Uint8 *)bytes + (size_t)offset, (size_t)size);
}

uint32_t idris_sdl3_ioReadScalar(void * stream, uint32_t width, uint32_t big, void * out)
{
    uint64_t result;
    if (!out) return SDL_SetError("Missing scalar output");
    switch (width) {
    case 1: { Uint8 v = 0; if (!SDL_ReadU8(stream, &v)) return false; result = v; break; }
    case 2: { Uint16 v = 0; if (!(big ? SDL_ReadU16BE(stream, &v) : SDL_ReadU16LE(stream, &v))) return false; result = v; break; }
    case 4: { Uint32 v = 0; if (!(big ? SDL_ReadU32BE(stream, &v) : SDL_ReadU32LE(stream, &v))) return false; result = v; break; }
    case 8: { Uint64 v = 0; if (!(big ? SDL_ReadU64BE(stream, &v) : SDL_ReadU64LE(stream, &v))) return false; result = v; break; }
    default: return SDL_SetError("Invalid scalar width");
    }
    SDL_memcpy(out, &result, sizeof(result));
    return true;
}

uint64_t idris_sdl3_ioScalarValue(void * ptr)
{
    uint64_t value;
    SDL_memcpy(&value, ptr, sizeof(value));
    return value;
}

uint32_t idris_sdl3_ioWriteScalar(void * stream, uint32_t width, uint32_t big, uint64_t value)
{
    switch (width) {
    case 1: return SDL_WriteU8(stream, (Uint8)value);
    case 2: return (big ? SDL_WriteU16BE(stream, (Uint16)value) : SDL_WriteU16LE(stream, (Uint16)value));
    case 4: return (big ? SDL_WriteU32BE(stream, (Uint32)value) : SDL_WriteU32LE(stream, (Uint32)value));
    case 8: return (big ? SDL_WriteU64BE(stream, (Uint64)value) : SDL_WriteU64LE(stream, (Uint64)value));
    default: return SDL_SetError("Invalid scalar width");
    }
}

char * idris_sdl3_fsBasePath(void)
{
    return copy_filesystem_string(SDL_GetBasePath());
}

char * idris_sdl3_fsPrefPath(const char * org, const char * app)
{
    return SDL_GetPrefPath(org, app);
}

char * idris_sdl3_fsCurrentDirectory(void)
{
    return SDL_GetCurrentDirectory();
}

char * idris_sdl3_fsUserFolder(uint32_t tag)
{
    SDL_Folder folder;
    switch (tag) {
    case 0: folder = SDL_FOLDER_HOME; break;
    case 1: folder = SDL_FOLDER_DESKTOP; break;
    case 2: folder = SDL_FOLDER_DOCUMENTS; break;
    case 3: folder = SDL_FOLDER_DOWNLOADS; break;
    case 4: folder = SDL_FOLDER_MUSIC; break;
    case 5: folder = SDL_FOLDER_PICTURES; break;
    case 6: folder = SDL_FOLDER_PUBLICSHARE; break;
    case 7: folder = SDL_FOLDER_SAVEDGAMES; break;
    case 8: folder = SDL_FOLDER_SCREENSHOTS; break;
    case 9: folder = SDL_FOLDER_TEMPLATES; break;
    case 10: folder = SDL_FOLDER_VIDEOS; break;
    default: SDL_SetError("Invalid user folder"); return NULL;
    }
    return copy_filesystem_string(SDL_GetUserFolder(folder));
}

uint32_t idris_sdl3_fsCreateDirectory(const char * path)
{
    return SDL_CreateDirectory(path);
}

uint32_t idris_sdl3_fsRemovePath(const char * path)
{
    return SDL_RemovePath(path);
}

uint32_t idris_sdl3_fsRenamePath(const char * source, const char * target)
{
    if (!source || !target || SDL_strcmp(source, target) == 0)
        return SDL_SetError("Source and destination must differ");
    return SDL_RenamePath(source, target);
}

uint32_t idris_sdl3_fsCopyFile(const char * source, const char * target)
{
    if (!source || !target || SDL_strcmp(source, target) == 0)
        return SDL_SetError("Source and destination must differ");
    return SDL_CopyFile(source, target);
}

uint32_t idris_sdl3_fsPathExists(const char * path)
{
    return SDL_GetPathInfo(path, NULL);
}

void * idris_sdl3_fsPathInfo(const char * path)
{
    SDL_PathInfo info = {0};
    if (!SDL_GetPathInfo(path, &info)) return NULL;
    SDL_PathInfo *result = SDL_malloc(sizeof(*result));
    if (!result) { SDL_SetError("Unable to allocate path metadata"); return NULL; }
    *result = info;
    return result;
}

uint32_t idris_sdl3_fsPathType(void * ptr)
{
    switch (((const SDL_PathInfo *)ptr)->type) {
    case SDL_PATHTYPE_NONE: return 0;
    case SDL_PATHTYPE_FILE: return 1;
    case SDL_PATHTYPE_DIRECTORY: return 2;
    case SDL_PATHTYPE_OTHER: return 3;
    default: return UINT32_MAX;
    }
}

uint64_t idris_sdl3_fsPathSize(void * ptr)
{
    return ((const SDL_PathInfo *)ptr)->size;
}

int64_t idris_sdl3_fsPathCreated(void * ptr)
{
    return ((const SDL_PathInfo *)ptr)->create_time;
}

int64_t idris_sdl3_fsPathModified(void * ptr)
{
    return ((const SDL_PathInfo *)ptr)->modify_time;
}

int64_t idris_sdl3_fsPathAccessed(void * ptr)
{
    return ((const SDL_PathInfo *)ptr)->access_time;
}

char * idris_sdl3_fsEntryDirectory(void * entry)
{
    return copy_filesystem_string(((const IdrisDirectoryEntry *)entry)->directory);
}

char * idris_sdl3_fsEntryName(void * entry)
{
    return copy_filesystem_string(((const IdrisDirectoryEntry *)entry)->name);
}

void * idris_sdl3_fsGlob(const char * path, const char * pattern, uint32_t has_pattern, uint32_t ignore_case)
{
    int count = 0;
    char **items = SDL_GlobDirectory(path, has_pattern ? pattern : NULL,
        ignore_case ? SDL_GLOB_CASEINSENSITIVE : 0, &count);
    if (!items) return NULL;
    if (count < 0) {
        SDL_free(items); SDL_SetError("Invalid glob result count"); return NULL;
    }
    IdrisGlobResult *result = SDL_malloc(sizeof(*result));
    if (!result) { SDL_free(items); SDL_SetError("Unable to allocate glob snapshot"); return NULL; }
    result->items = items;
    result->count = (uint32_t)count;
    return result;
}

uint32_t idris_sdl3_fsGlobCount(void * ptr)
{
    return ((const IdrisGlobResult *)ptr)->count;
}

char * idris_sdl3_fsGlobAt(void * ptr, uint32_t index)
{
    const IdrisGlobResult *result = ptr;
    if (!result || index >= result->count) {
        SDL_SetError("Invalid glob result index"); return NULL;
    }
    return copy_filesystem_string(result->items[index]);
}

void idris_sdl3_fsDestroyGlob(void * ptr)
{
    IdrisGlobResult *result = ptr;
    if (result) { SDL_free(result->items); SDL_free(result); }
}

void * idris_sdl3_storageOpenTitle(const char * path, uint32_t present, uint32_t props)
{
    return SDL_OpenTitleStorage(present ? path : NULL, props);
}

void * idris_sdl3_storageOpenUser(const char * org, const char * app, uint32_t props)
{
    return SDL_OpenUserStorage(org, app, props);
}

void * idris_sdl3_storageOpenFile(const char * path)
{
    return SDL_OpenFileStorage(path);
}

uint32_t idris_sdl3_storageClose(void * storage)
{
    return SDL_CloseStorage(storage);
}

uint32_t idris_sdl3_storageReady(void * storage)
{
    return SDL_StorageReady(storage);
}

uint64_t idris_sdl3_storageSpaceRemaining(void * storage)
{
    return SDL_GetStorageSpaceRemaining(storage);
}

void * idris_sdl3_storageFileSize(void * storage, const char * path)
{
    Uint64 size = 0;
    if (!SDL_GetStorageFileSize(storage, path, &size)) return NULL;
    Uint64 *result = SDL_malloc(sizeof(*result));
    if (!result) { SDL_SetError("Unable to allocate storage size"); return NULL; }
    *result = size;
    return result;
}

uint64_t idris_sdl3_storageSizeValue(void * ptr)
{
    return *(const Uint64 *)ptr;
}

uint32_t idris_sdl3_storageReadFile(void * storage, const char * path, void * buffer, uint64_t length)
{
    if (!buffer || length > SIZE_MAX) return SDL_SetError("Invalid storage buffer length");
    Uint64 actual = 0;
    if (!SDL_GetStorageFileSize(storage, path, &actual)) return false;
    if (actual != length) return SDL_SetError("Storage file size does not match buffer");
    return SDL_ReadStorageFile(storage, path, buffer, length);
}

uint32_t idris_sdl3_storageWriteFile(void * storage, const char * path, void * buffer, uint64_t length)
{
    if (!buffer || length > SIZE_MAX) return SDL_SetError("Invalid storage buffer length");
    return SDL_WriteStorageFile(storage, path, buffer, length);
}

void * idris_sdl3_storagePathInfo(void * storage, const char * path)
{
    SDL_PathInfo info = {0};
    if (!SDL_GetStoragePathInfo(storage, path, &info)) return NULL;
    SDL_PathInfo *result = SDL_malloc(sizeof(*result));
    if (!result) { SDL_SetError("Unable to allocate storage metadata"); return NULL; }
    *result = info;
    return result;
}

uint32_t idris_sdl3_storagePathExists(void * storage, const char * path)
{
    return SDL_GetStoragePathInfo(storage, path, NULL);
}

uint32_t idris_sdl3_storageCreateDirectory(void * storage, const char * path)
{
    return SDL_CreateStorageDirectory(storage, path);
}

uint32_t idris_sdl3_storageRemovePath(void * storage, const char * path)
{
    return SDL_RemoveStoragePath(storage, path);
}

uint32_t idris_sdl3_storageRenamePath(void * storage, const char * source, const char * target)
{
    if (!source || !target || SDL_strcmp(source, target) == 0)
        return SDL_SetError("Source and destination must differ");
    return SDL_RenameStoragePath(storage, source, target);
}

uint32_t idris_sdl3_storageCopyFile(void * storage, const char * source, const char * target)
{
    if (!source || !target || SDL_strcmp(source, target) == 0)
        return SDL_SetError("Source and destination must differ");
    return SDL_CopyStorageFile(storage, source, target);
}

void * idris_sdl3_storageGlob(void * storage, const char * path, const char * pattern, uint32_t present, uint32_t ignore_case)
{
    int count = 0;
    char **items = SDL_GlobStorageDirectory(storage, path, present ? pattern : NULL,
        ignore_case ? SDL_GLOB_CASEINSENSITIVE : 0, &count);
    if (!items) return NULL;
    if (count < 0) {
        SDL_free(items); SDL_SetError("Invalid storage glob count"); return NULL;
    }
    IdrisGlobResult *result = SDL_malloc(sizeof(*result));
    if (!result) { SDL_free(items); SDL_SetError("Unable to allocate storage glob snapshot"); return NULL; }
    result->items = items;
    result->count = (uint32_t)count;
    return result;
}

void * idris_sdl3_callbackOpenWatch(uint32_t capacity)
{
    return callback_open(0, NULL, capacity);
}

void * idris_sdl3_callbackOpenLog(uint32_t capacity)
{
    return callback_open(1, NULL, capacity);
}

void * idris_sdl3_callbackOpenAudio(void * stream, uint32_t direction, uint32_t capacity)
{
    if (direction > 1) { SDL_SetError("Invalid audio callback direction"); return NULL; }
    return callback_open(2 + direction, stream, capacity);
}

uint32_t idris_sdl3_callbackClose(void * queue)
{
    return callback_close(queue);
}

void * idris_sdl3_callbackPop(void * queue)
{
    return callback_pop(queue);
}

uint32_t idris_sdl3_callbackCode(void * notice)
{
    return ((const IdrisCallbackNotice *)notice)->code;
}

uint64_t idris_sdl3_callbackTimestamp(void * notice)
{
    return ((const IdrisCallbackNotice *)notice)->timestamp;
}

int64_t idris_sdl3_callbackFirst(void * notice)
{
    return ((const IdrisCallbackNotice *)notice)->first;
}

int64_t idris_sdl3_callbackSecond(void * notice)
{
    return ((const IdrisCallbackNotice *)notice)->second;
}

uint32_t idris_sdl3_callbackTruncated(void * notice)
{
    return ((const IdrisCallbackNotice *)notice)->truncated;
}

char * idris_sdl3_callbackText(void * notice)
{
    char *copy = copy_string(((const IdrisCallbackNotice *)notice)->text);
    if (!copy) SDL_SetError("Unable to copy log notification");
    return copy;
}

void * idris_sdl3_callbackStats(void * queue)
{
    return callback_stats(queue);
}

uint64_t idris_sdl3_callbackStatAt(void * stats, uint32_t index)
{
    return index < 2 ? ((const uint64_t *)stats)[index] : 0;
}

uint32_t idris_sdl3_callbackContention(void)
{
    return atomic_load_explicit(&callback_contention, memory_order_relaxed);
}

uint32_t idris_sdl3_callbackFilterOpen(uint32_t mode, uint32_t event_type)
{
    return callback_filter_open(mode, event_type);
}

uint32_t idris_sdl3_callbackFilterClose(void)
{
    return callback_filter_close();
}

void * idris_sdl3_threadStartStatus(const char * name, uint32_t delay, int64_t status)
{
    return start_native_thread(name, 0, NULL, delay, (int)status);
}

void * idris_sdl3_threadStartJob(const char * name, uint32_t kind, void * data, uint32_t count, int64_t value)
{
    if (kind == 0 || kind > 4) { SDL_SetError("Invalid borrowed thread job"); return NULL; } return start_native_thread(name, kind, data, count, (int)value);
}

int64_t idris_sdl3_threadJoin(void * job)
{
    return join_native_thread(job);
}

void idris_sdl3_threadDestroy(void * job)
{
    if (job) { join_native_thread(job); SDL_free(job); }
}

uint32_t idris_sdl3_threadState(void * job)
{
    SDL_Thread *thread = ((IdrisNativeThread *)job)->thread;
    if (!thread) return 4;
    switch (SDL_GetThreadState(thread)) {
    case SDL_THREAD_ALIVE: return 1;
    case SDL_THREAD_DETACHED: return 2;
    case SDL_THREAD_COMPLETE: return 3;
    default: return 0;
    }
}

uint64_t idris_sdl3_threadID(void * job)
{
    SDL_Thread *thread = ((IdrisNativeThread *)job)->thread; return thread ? SDL_GetThreadID(thread) : 0;
}

char * idris_sdl3_threadName(void * job)
{
    SDL_Thread *thread = ((IdrisNativeThread *)job)->thread; return thread ? copy_string(SDL_GetThreadName(thread)) : NULL;
}

uint64_t idris_sdl3_currentThreadID(void)
{
    return SDL_GetCurrentThreadID();
}

char * idris_sdl3_currentThreadName(void)
{
    #if SDL_VERSION_ATLEAST(3, 6, 0)
    return copy_string(SDL_GetCurrentThreadName());
#else
    return NULL;
#endif
}

uint32_t idris_sdl3_threadPriority(uint32_t priority)
{
    switch (priority) {
    case 0: return SDL_SetCurrentThreadPriority(SDL_THREAD_PRIORITY_LOW);
    case 1: return SDL_SetCurrentThreadPriority(SDL_THREAD_PRIORITY_NORMAL);
    case 2: return SDL_SetCurrentThreadPriority(SDL_THREAD_PRIORITY_HIGH);
    case 3: return SDL_SetCurrentThreadPriority(SDL_THREAD_PRIORITY_TIME_CRITICAL);
    default: return SDL_SetError("Invalid thread priority");
    }
}

uint32_t idris_sdl3_tlsSetValue(uint64_t value)
{
    return set_thread_local(value);
}

void * idris_sdl3_tlsGetCell(void)
{
    IdrisThreadLocal *cell = SDL_GetTLS(&idris_thread_local_key); return cell && cell->present ? cell : NULL;
}

uint64_t idris_sdl3_tlsCellValue(void * cell)
{
    return ((IdrisThreadLocal *)cell)->value;
}

void idris_sdl3_tlsClearValue(void)
{
    IdrisThreadLocal *cell = SDL_GetTLS(&idris_thread_local_key); if (cell) cell->present = false;
}

void * idris_sdl3_createMutex(void)
{
    return SDL_CreateMutex();
}

void idris_sdl3_destroyMutex(void * resource)
{
    SDL_DestroyMutex(resource);
}

void * idris_sdl3_createRWLock(void)
{
    return SDL_CreateRWLock();
}

void idris_sdl3_destroyRWLock(void * resource)
{
    SDL_DestroyRWLock(resource);
}

void * idris_sdl3_createCondition(void)
{
    return SDL_CreateCondition();
}

void idris_sdl3_destroyCondition(void * resource)
{
    SDL_DestroyCondition(resource);
}

void idris_sdl3_lockMutex(void * resource)
{
    SDL_LockMutex(resource);
}

void idris_sdl3_unlockMutex(void * resource)
{
    SDL_UnlockMutex(resource);
}

void idris_sdl3_lockRead(void * resource)
{
    SDL_LockRWLockForReading(resource);
}

void idris_sdl3_lockWrite(void * resource)
{
    SDL_LockRWLockForWriting(resource);
}

void idris_sdl3_unlockRWLock(void * resource)
{
    SDL_UnlockRWLock(resource);
}

void idris_sdl3_signalCondition(void * resource)
{
    SDL_SignalCondition(resource);
}

void idris_sdl3_broadcastCondition(void * resource)
{
    SDL_BroadcastCondition(resource);
}

uint32_t idris_sdl3_tryLockMutex(void * resource)
{
    return SDL_TryLockMutex(resource);
}

uint32_t idris_sdl3_tryLockRead(void * resource)
{
    return SDL_TryLockRWLockForReading(resource);
}

uint32_t idris_sdl3_tryLockWrite(void * resource)
{
    return SDL_TryLockRWLockForWriting(resource);
}

uint32_t idris_sdl3_tryWaitSemaphore(void * resource)
{
    return SDL_TryWaitSemaphore(resource);
}

void * idris_sdl3_createSemaphore(uint32_t initial)
{
    return SDL_CreateSemaphore(initial);
}

void idris_sdl3_destroySemaphore(void * resource)
{
    SDL_DestroySemaphore(resource);
}

void idris_sdl3_signalSemaphore(void * resource)
{
    SDL_SignalSemaphore(resource);
}

void idris_sdl3_waitSemaphore(void * resource)
{
    SDL_WaitSemaphore(resource);
}

uint32_t idris_sdl3_semaphoreValue(void * resource)
{
    return SDL_GetSemaphoreValue(resource);
}

uint32_t idris_sdl3_waitSemaphoreTimeout(void * resource, int64_t ms)
{
    return SDL_WaitSemaphoreTimeout(resource, (Sint32)ms);
}

void idris_sdl3_waitCondition(void * condition, void * mutex)
{
    SDL_WaitCondition(condition, mutex);
}

uint32_t idris_sdl3_waitConditionTimeout(void * condition, void * mutex, int64_t ms)
{
    return SDL_WaitConditionTimeout(condition, mutex, (Sint32)ms);
}

void * idris_sdl3_createAtomicInt(int64_t initial)
{
    SDL_AtomicInt *cell = SDL_calloc(1, sizeof(*cell)); if (cell) SDL_SetAtomicInt(cell, initial); return cell;
}

int64_t idris_sdl3_getAtomicInt(void * cell)
{
    return SDL_GetAtomicInt(cell);
}

int64_t idris_sdl3_setAtomicInt(void * cell, int64_t value)
{
    return SDL_SetAtomicInt(cell, value);
}

uint32_t idris_sdl3_casAtomicInt(void * cell, int64_t expected, int64_t desired)
{
    return SDL_CompareAndSwapAtomicInt(cell, expected, desired);
}

void * idris_sdl3_createAtomicU32(uint32_t initial)
{
    SDL_AtomicU32 *cell = SDL_calloc(1, sizeof(*cell)); if (cell) SDL_SetAtomicU32(cell, initial); return cell;
}

uint32_t idris_sdl3_getAtomicU32(void * cell)
{
    return SDL_GetAtomicU32(cell);
}

uint32_t idris_sdl3_setAtomicU32(void * cell, uint32_t value)
{
    return SDL_SetAtomicU32(cell, value);
}

uint32_t idris_sdl3_casAtomicU32(void * cell, uint32_t expected, uint32_t desired)
{
    return SDL_CompareAndSwapAtomicU32(cell, expected, desired);
}

int64_t idris_sdl3_addAtomicInt(void * cell, int64_t delta)
{
    return add_native_atomic_int(cell, (int)delta);
}

uint32_t idris_sdl3_addAtomicU32(void * cell, uint32_t delta)
{
    uint32_t previous;
    do { previous = SDL_GetAtomicU32(cell); }
    while (!SDL_CompareAndSwapAtomicU32(cell, previous, previous + delta));
    return previous;
}

void * idris_sdl3_createAtomicPointer(void * initial)
{
    void **cell = SDL_calloc(1, sizeof(*cell)); if (cell) SDL_SetAtomicPointer(cell, initial); return cell;
}

void * idris_sdl3_getAtomicPointer(void * cell)
{
    return SDL_GetAtomicPointer(cell);
}

void * idris_sdl3_setAtomicPointer(void * cell, void * value)
{
    return SDL_SetAtomicPointer(cell, value);
}

uint32_t idris_sdl3_casAtomicPointer(void * cell, void * expected, void * desired)
{
    return SDL_CompareAndSwapAtomicPointer(cell, expected, desired);
}

void * idris_sdl3_createSpinLock(void)
{
    return SDL_calloc(1, sizeof(SDL_SpinLock));
}

void idris_sdl3_lockSpinLock(void * cell)
{
    SDL_LockSpinlock(cell);
}

uint32_t idris_sdl3_tryLockSpinLock(void * cell)
{
    return SDL_TryLockSpinlock(cell);
}

void idris_sdl3_unlockSpinLock(void * cell)
{
    SDL_UnlockSpinlock(cell);
}

void idris_sdl3_memoryBarrierAcquire(void)
{
    SDL_MemoryBarrierAcquire();
}

void idris_sdl3_memoryBarrierRelease(void)
{
    SDL_MemoryBarrierRelease();
}

void * idris_sdl3_asyncQueueCreate(uint32_t limit, uint64_t budget, uint32_t files)
{
    return async_queue_create(limit, budget, files);
}

uint32_t idris_sdl3_asyncQueueDestroy(void * queue)
{
    return async_queue_destroy(queue);
}

uint64_t idris_sdl3_asyncFileOpen(void * queue, const char * path, uint32_t mode)
{
    return async_file_open(queue, path, mode);
}

int64_t idris_sdl3_asyncFileSize(void * queue, uint64_t id)
{
    IdrisAsyncFile *f = *async_file_slot(queue, id);
    if (!f) { SDL_SetError("Async file is closed"); return -1; }
    return SDL_GetAsyncIOSize(f->file);
}

uint64_t idris_sdl3_asyncSubmitRead(void * queue, uint64_t id, uint64_t offset, uint64_t size)
{
    return async_submit_transfer(queue, id, 0, offset, size, NULL);
}

uint64_t idris_sdl3_asyncSubmitWrite(void * queue, uint64_t id, uint64_t offset, void * source, uint64_t capacity, uint64_t start, uint64_t size)
{
    if (capacity > SIZE_MAX || start > capacity || size > capacity - start ||
        !source || !size) { SDL_SetError("Invalid async write source range"); return 0; }
    return async_submit_transfer(queue, id, 1, offset, size, (const uint8_t *)source + (size_t)start);
}

uint64_t idris_sdl3_asyncSubmitClose(void * queue, uint64_t id, uint32_t flush)
{
    return async_submit_close(queue, id, flush != 0);
}

uint64_t idris_sdl3_asyncSubmitLoad(void * queue, const char * path)
{
    return async_submit_load(queue, path);
}

void * idris_sdl3_asyncTake(void * queue, int64_t timeout)
{
    if (timeout < 0 || timeout > INT32_MAX) { SDL_SetError("Invalid async wait timeout"); return NULL; }
    return async_take(queue, (int32_t)timeout);
}

uint32_t idris_sdl3_asyncTakeFailed(void * queue)
{
    return ((IdrisAsyncQueue *)queue)->take_failed;
}

void idris_sdl3_asyncRelease(void * queue, void * task)
{
    async_release(queue, task);
}

void idris_sdl3_asyncSignal(void * queue)
{
    SDL_SignalAsyncIOQueue(((IdrisAsyncQueue *)queue)->queue);
}

uint32_t idris_sdl3_asyncQueueCount(void * queue)
{
    return ((IdrisAsyncQueue *)queue)->count;
}

uint64_t idris_sdl3_asyncQueueBytes(void * queue)
{
    return ((IdrisAsyncQueue *)queue)->bytes;
}

uint64_t idris_sdl3_asyncOutcomeID(void * task)
{
    return ((IdrisAsyncTask *)task)->id;
}

uint64_t idris_sdl3_asyncOutcomeFileID(void * task)
{
    return ((IdrisAsyncTask *)task)->file_id;
}

uint64_t idris_sdl3_asyncOutcomeOffset(void * task)
{
    return ((IdrisAsyncTask *)task)->offset;
}

uint64_t idris_sdl3_asyncOutcomeRequested(void * task)
{
    return ((IdrisAsyncTask *)task)->requested;
}

uint64_t idris_sdl3_asyncOutcomeTransferred(void * task)
{
    return ((IdrisAsyncTask *)task)->transferred;
}

uint32_t idris_sdl3_asyncOutcomeKind(void * task)
{
    return ((IdrisAsyncTask *)task)->kind;
}

uint32_t idris_sdl3_asyncOutcomeResult(void * task)
{
    return ((IdrisAsyncTask *)task)->result;
}

char * idris_sdl3_asyncOutcomeDiagnostic(void * task)
{
    return copy_string(((IdrisAsyncTask *)task)->diagnostic);
}

uint32_t idris_sdl3_asyncCopyRead(void * task, uint64_t source_offset, void * dest, uint64_t capacity, uint64_t dest_offset, uint64_t size)
{
    return async_copy_read(task, source_offset, dest, capacity, dest_offset, size);
}

uint32_t idris_sdl3_appLoopEnter(void)
{
    if (platform_loop_active) return SDL_SetError("Application loop is already active");
    platform_loop_active = true;
    return true;
}

void idris_sdl3_appLoopLeave(void)
{
    platform_loop_active = false;
}

uint32_t idris_sdl3_hostLifecycle(uint32_t tag)
{
    switch (tag) {
    case 0: SDL_OnApplicationWillEnterBackground(); return true;
    case 1: SDL_OnApplicationDidEnterBackground(); return true;
    case 2: SDL_OnApplicationWillEnterForeground(); return true;
    case 3: SDL_OnApplicationDidEnterForeground(); return true;
    case 4: SDL_OnApplicationDidReceiveMemoryWarning(); return true;
    case 5: SDL_OnApplicationWillTerminate(); return true;
    default: return SDL_SetError("Invalid lifecycle notification");
    }
}

uint32_t idris_sdl3_appMetadataSet(uint32_t tag, const char * value, uint32_t present)
{
    const char *key = platform_metadata_key(tag);
    if (!key) return SDL_SetError("Invalid application metadata key");
    return SDL_SetAppMetadataProperty(key, present ? value : NULL);
}

char * idris_sdl3_appMetadataGet(uint32_t tag)
{
    const char *key = platform_metadata_key(tag);
    if (!key) { SDL_SetError("Invalid application metadata key"); return NULL; }
    SDL_ClearError();
    const char *value = SDL_GetAppMetadataProperty(key);
    if (!value) return NULL;
    char *copy = copy_string(value);
    if (!copy) SDL_SetError("Unable to copy application metadata");
    return copy;
}

char * idris_sdl3_platformName(void)
{
    return copy_string(SDL_GetPlatform());
}

uint32_t idris_sdl3_platformSandbox(void)
{
    switch (SDL_GetSandbox()) {
    case SDL_SANDBOX_NONE: return 0;
    case SDL_SANDBOX_UNKNOWN_CONTAINER: return 1;
    case SDL_SANDBOX_FLATPAK: return 2;
    case SDL_SANDBOX_SNAP: return 3;
    case SDL_SANDBOX_MACOS: return 4;
#if SDL_VERSION_ATLEAST(3, 6, 0)
    case SDL_SANDBOX_LOMIRI: return 5;
#endif
    default: return UINT32_MAX;
    }
}

uint32_t idris_sdl3_platformFormFactor(void)
{
    #if SDL_VERSION_ATLEAST(3, 6, 0)
    switch (SDL_GetDeviceFormFactor()) {
    case SDL_FORMFACTOR_DESKTOP: return 1;
    case SDL_FORMFACTOR_LAPTOP: return 2;
    case SDL_FORMFACTOR_PHONE: return 3;
    case SDL_FORMFACTOR_TABLET: return 4;
    case SDL_FORMFACTOR_CONSOLE: return 5;
    case SDL_FORMFACTOR_HANDHELD: return 6;
    case SDL_FORMFACTOR_WATCH: return 7;
    case SDL_FORMFACTOR_TV: return 8;
    case SDL_FORMFACTOR_HEADSET: return 9;
    case SDL_FORMFACTOR_CAR: return 10;
    default: return 0;
    }
#else
    if (SDL_IsTablet()) return 4;
    if (SDL_IsTV()) return 8;
    return 0;
#endif
}

int64_t idris_sdl3_logicalCPUCores(void)
{
    return SDL_GetNumLogicalCPUCores();
}

int64_t idris_sdl3_cpuCacheLineSize(void)
{
    return SDL_GetCPUCacheLineSize();
}

int64_t idris_sdl3_systemRAM(void)
{
    return SDL_GetSystemRAM();
}

int64_t idris_sdl3_systemPageSize(void)
{
    return SDL_GetSystemPageSize();
}

uint64_t idris_sdl3_simdAlignment(void)
{
    return SDL_GetSIMDAlignment();
}

uint32_t idris_sdl3_cpuFeature(uint32_t tag)
{
    switch (tag) {
    case 0: return SDL_HasAltiVec();
    case 1: return SDL_HasMMX();
    case 2: return SDL_HasSSE();
    case 3: return SDL_HasSSE2();
    case 4: return SDL_HasSSE3();
    case 5: return SDL_HasSSE41();
    case 6: return SDL_HasSSE42();
    case 7: return SDL_HasAVX();
    case 8: return SDL_HasAVX2();
    case 9: return SDL_HasAVX512F();
    case 10: return SDL_HasARMSIMD();
    case 11: return SDL_HasNEON();
    case 12: return SDL_HasLSX();
    case 13: return SDL_HasLASX();
    default: return false;
    }
}

void * idris_sdl3_platformPower(void)
{
    return platform_power();
}

void * idris_sdl3_platformLocales(uint32_t maximum)
{
    return platform_locales(maximum);
}

void idris_sdl3_platformLocalesFree(void * list)
{
    platform_locales_free(list);
}

uint32_t idris_sdl3_platformLocaleCount(void * list)
{
    return ((IdrisLocaleList *)list)->count;
}

char * idris_sdl3_platformLocaleLanguage(void * list, uint32_t index)
{
    IdrisLocaleList *snapshot = list;
    if (index >= snapshot->count) { SDL_SetError("Invalid locale index"); return NULL; }
    return copy_string(snapshot->locales[index]->language);
}

uint32_t idris_sdl3_platformLocaleHasCountry(void * list, uint32_t index)
{
    IdrisLocaleList *snapshot = list;
    return index < snapshot->count && snapshot->locales[index]->country != NULL;
}

char * idris_sdl3_platformLocaleCountry(void * list, uint32_t index)
{
    IdrisLocaleList *snapshot = list;
    if (index >= snapshot->count) { SDL_SetError("Invalid locale index"); return NULL; }
    return copy_string(snapshot->locales[index]->country);
}

uint32_t idris_sdl3_platformOpenURL(const char * url)
{
    return SDL_OpenURL(url);
}

uint32_t idris_sdl3_platformClipboardSet(uint32_t primary, const char * value)
{
    return primary ? SDL_SetPrimarySelectionText(value) : SDL_SetClipboardText(value);
}

char * idris_sdl3_platformClipboardGet(uint32_t primary)
{
    return platform_clipboard_text(primary != 0);
}

uint32_t idris_sdl3_platformClipboardHas(uint32_t primary)
{
    return primary ? SDL_HasPrimarySelectionText() : SDL_HasClipboardText();
}

uint32_t idris_sdl3_platformMessageBox(uint32_t tag, const char * title, const char * message)
{
    return platform_message_box(tag, title, message, NULL);
}

uint32_t idris_sdl3_platformWindowMessageBox(uint32_t tag, const char * title, const char * message, void * window)
{
    return platform_message_box(tag, title, message, window);
}

uint32_t idris_sdl3_platformAndroidSupported(void)
{
    #ifdef SDL_PLATFORM_ANDROID
    return true;
#else
    return false;
#endif
}

int64_t idris_sdl3_platformAndroidSDK(void)
{
    #ifdef SDL_PLATFORM_ANDROID
    return SDL_GetAndroidSDKVersion();
#else
    SDL_SetError("Android integration is unavailable"); return -1;
#endif
}

char * idris_sdl3_platformAndroidPath(uint32_t tag)
{
    #ifdef SDL_PLATFORM_ANDROID
    switch (tag) {
    case 0: return copy_string(SDL_GetAndroidInternalStoragePath());
    case 1: return copy_string(SDL_GetAndroidExternalStoragePath());
    case 2: return copy_string(SDL_GetAndroidCachePath());
    default: SDL_SetError("Invalid Android path selector"); return NULL;
    }
#else
    (void)tag; SDL_SetError("Android integration is unavailable"); return NULL;
#endif
}

uint32_t idris_sdl3_platformAndroidStorage(void)
{
    #ifdef SDL_PLATFORM_ANDROID
    Uint32 state = SDL_GetAndroidExternalStorageState();
    return ((state & SDL_ANDROID_EXTERNAL_STORAGE_READ) ? 1u : 0u) |
           ((state & SDL_ANDROID_EXTERNAL_STORAGE_WRITE) ? 2u : 0u);
#else
    return 0;
#endif
}

int64_t idris_sdl3_cameraDriverCount(void)
{
    return SDL_GetNumCameraDrivers();
}

char * idris_sdl3_cameraDriver(int64_t index)
{
    return copy_string(SDL_GetCameraDriver((int)index));
}

char * idris_sdl3_cameraCurrentDriver(void)
{
    return copy_string(SDL_GetCurrentCameraDriver());
}

void * idris_sdl3_cameraIDs(void)
{
    return SDL_GetCameras(NULL);
}

uint32_t idris_sdl3_cameraIDAt(void * ids, uint32_t index)
{
    return ((SDL_CameraID *)ids)[index];
}

char * idris_sdl3_cameraName(uint32_t id)
{
    return copy_string(SDL_GetCameraName(id));
}

uint32_t idris_sdl3_cameraPosition(uint32_t id)
{
    switch (SDL_GetCameraPosition(id)) {
    case SDL_CAMERA_POSITION_FRONT_FACING: return 1;
    case SDL_CAMERA_POSITION_BACK_FACING: return 2;
    default: return 0;
    }
}

void * idris_sdl3_cameraFormats(uint32_t id, uint32_t maximum)
{
    return remaining_camera_formats(id, maximum);
}

void idris_sdl3_cameraFormatsFree(void * formats)
{
    remaining_camera_formats_free(formats);
}

uint32_t idris_sdl3_cameraFormatCount(void * formats)
{
    return ((IdrisCameraFormats *)formats)->count;
}

void * idris_sdl3_cameraFormatAt(void * formats, uint32_t index)
{
    IdrisCameraFormats *list = formats;
    if (index >= list->count) { SDL_SetError("Invalid camera format index"); return NULL; }
    return remaining_camera_spec(list->items[index]);
}

void * idris_sdl3_cameraOpenDefault(uint32_t id)
{
    return SDL_OpenCamera(id, NULL);
}

void * idris_sdl3_cameraOpenSpec(uint32_t id, uint32_t format, uint32_t colorspace, int64_t w, int64_t h, int64_t num, int64_t den)
{
    if (w <= 0 || w > INT_MAX || h <= 0 || h > INT_MAX ||
        num <= 0 || num > INT_MAX || den <= 0 || den > INT_MAX) {
        SDL_SetError("Invalid camera format dimensions or framerate"); return NULL;
    }
    SDL_CameraSpec spec = { (SDL_PixelFormat)format, (SDL_Colorspace)colorspace, (int)w, (int)h, (int)num, (int)den };
    return SDL_OpenCamera(id, &spec);
}

void idris_sdl3_cameraClose(void * camera)
{
    SDL_CloseCamera(camera);
}

int64_t idris_sdl3_cameraPermission(void * camera)
{
    return SDL_GetCameraPermissionState(camera);
}

uint32_t idris_sdl3_cameraGetID(void * camera)
{
    return SDL_GetCameraID(camera);
}

void * idris_sdl3_cameraGetFormat(void * camera)
{
    SDL_CameraSpec spec;
    if (!SDL_GetCameraFormat(camera, &spec)) return NULL;
    return remaining_camera_spec(&spec);
}

void * idris_sdl3_cameraCopy(void * camera)
{
    return remaining_camera_copy(camera);
}

void idris_sdl3_cameraCopyFree(void * copy)
{
    remaining_camera_copy_free(copy);
}

uint32_t idris_sdl3_cameraCopyHasFrame(void * copy)
{
    return ((IdrisCameraCopy *)copy)->surface != NULL;
}

uint64_t idris_sdl3_cameraCopyTimestamp(void * copy)
{
    return ((IdrisCameraCopy *)copy)->timestamp;
}

void * idris_sdl3_cameraCopyTake(void * copy)
{
    return remaining_camera_copy_take(copy);
}

void * idris_sdl3_timeCurrent(void)
{
    SDL_Time value;
    if (!SDL_GetCurrentTime(&value)) return NULL;
    return copy_ints4(value, 0, 0, 0);
}

void * idris_sdl3_timeToDate(int64_t ticks, uint32_t local)
{
    SDL_DateTime dt;
    /* Normalize fractions before the native call, including pre-epoch time.
       Some SDL 3.4 backends truncate negative fractions toward zero. */
    int64_t seconds = ticks / INT64_C(1000000000);
    int64_t fraction = ticks % INT64_C(1000000000);
    if (fraction < 0) { --seconds; fraction += INT64_C(1000000000); }
    if (seconds < INT64_MIN / INT64_C(1000000000)) {
        SDL_SetError("Time below representable whole-second boundary"); return NULL;
    }
    if (!SDL_TimeToDateTime(seconds * INT64_C(1000000000), &dt, local != 0)) return NULL;
    dt.nanosecond = (int)fraction;
    int64_t *r = SDL_malloc(9 * sizeof(*r));
    if (!r) return NULL;
    r[0]=dt.year; r[1]=dt.month; r[2]=dt.day; r[3]=dt.hour; r[4]=dt.minute;
    r[5]=dt.second; r[6]=dt.nanosecond; r[7]=dt.day_of_week; r[8]=dt.utc_offset;
    return r;
}

void * idris_sdl3_dateToTime(int64_t year, int64_t month, int64_t day, int64_t hour, int64_t minute, int64_t second, int64_t nano, int64_t offset)
{
    if (year < 1677 || year > 2262 || month < 1 || month > 12 ||
        day < 1 || day > SDL_GetDaysInMonth((int)year, (int)month) ||
        hour < 0 || hour > 23 || minute < 0 || minute > 59 || second < 0 || second > 59 ||
        nano < 0 || nano > 999999999 || offset < -86399 || offset > 86399) {
        SDL_SetError("Invalid or unsupported calendar date"); return NULL;
    }
    SDL_DateTime dt = { .year=(int)year, .month=(int)month, .day=(int)day,
        .hour=(int)hour, .minute=(int)minute, .second=(int)second,
        .nanosecond=(int)nano, .utc_offset=(int)offset };
    SDL_Time value;
    if (!SDL_DateTimeToTime(&dt, &value)) return NULL;
    return copy_ints4(value, 0, 0, 0);
}

int64_t idris_sdl3_timeDaysInMonth(int64_t year, int64_t month)
{
    return SDL_GetDaysInMonth((int)year, (int)month);
}

int64_t idris_sdl3_timeDayOfYear(int64_t year, int64_t month, int64_t day)
{
    return SDL_GetDayOfYear((int)year, (int)month, (int)day);
}

int64_t idris_sdl3_timeDayOfWeek(int64_t year, int64_t month, int64_t day)
{
    return SDL_GetDayOfWeek((int)year, (int)month, (int)day);
}

void * idris_sdl3_timeLocalePreferences(void)
{
    SDL_DateFormat date; SDL_TimeFormat time;
    if (!SDL_GetDateTimeLocalePreferences(&date, &time)) return NULL;
    return copy_ints4(date, time, 0, 0);
}

void * idris_sdl3_environmentCreate(uint32_t populated)
{
    return SDL_CreateEnvironment(populated != 0);
}

void idris_sdl3_environmentDestroy(void * env)
{
    SDL_DestroyEnvironment(env);
}

char * idris_sdl3_environmentGet(void * env, const char * name)
{
    SDL_ClearError();
    const char *value = SDL_GetEnvironmentVariable(env, name);
    if (!value) return NULL;
    char *copy = copy_string(value);
    if (!copy) SDL_SetError("Unable to copy variable");
    return copy;
}

uint32_t idris_sdl3_environmentSet(void * env, const char * name, const char * value, uint32_t overwrite)
{
    return SDL_SetEnvironmentVariable(env, name, value, overwrite != 0);
}

uint32_t idris_sdl3_environmentUnset(void * env, const char * name)
{
    return SDL_UnsetEnvironmentVariable(env, name);
}

void * idris_sdl3_environmentList(void * env, uint32_t max)
{
    return remaining_environment_list(env, max);
}

void idris_sdl3_environmentListFree(void * list)
{
    remaining_environment_list_free(list);
}

uint32_t idris_sdl3_environmentListCount(void * list)
{
    return ((IdrisEnvironmentList *)list)->count;
}

char * idris_sdl3_environmentListAt(void * list, uint32_t index)
{
    IdrisEnvironmentList *snapshot = list;
    if (index >= snapshot->count) { SDL_SetError("Invalid environment index"); return NULL; }
    return copy_string(snapshot->items[index]);
}

void * idris_sdl3_argvCreate(uint32_t count)
{
    return remaining_argv(count);
}

uint32_t idris_sdl3_argvSet(void * args, uint32_t index, const char * value)
{
    return remaining_argv_set(args, index, value);
}

void idris_sdl3_argvFree(void * args)
{
    remaining_argv_free(args);
}

void * idris_sdl3_processStart(void * args)
{
    return remaining_process_start(args, NULL);
}

void * idris_sdl3_processStartEnv(void * args, void * env)
{
    return remaining_process_start(args, env);
}

void idris_sdl3_processDestroy(void * process)
{
    SDL_DestroyProcess(process);
}

void * idris_sdl3_processStatus(void * process, uint32_t block)
{
    return remaining_process_status(process, block != 0);
}

uint32_t idris_sdl3_processKill(void * process, uint32_t force)
{
    return SDL_KillProcess(process, force != 0);
}

void * idris_sdl3_sharedLoad(const char * path)
{
    return SDL_LoadObject(path);
}

void idris_sdl3_sharedUnload(void * object)
{
    SDL_UnloadObject(object);
}

void * idris_sdl3_sharedSymbol(void * object, const char * name)
{
    return remaining_symbol(object, name);
}

void * idris_sdl3_checksumCRC16(void * buffer, uint64_t capacity, uint64_t offset, uint64_t length, uint32_t seed)
{
    if (capacity > SIZE_MAX || offset > capacity || length > capacity - offset) {
        SDL_SetError("Invalid checksum range"); return NULL;
    }
    return copy_ints4(SDL_crc16((Uint16)seed, (const Uint8 *)buffer + (size_t)offset, (size_t)length), 0, 0, 0);
}

void * idris_sdl3_checksumCRC32(void * buffer, uint64_t capacity, uint64_t offset, uint64_t length, uint32_t seed)
{
    if (capacity > SIZE_MAX || offset > capacity || length > capacity - offset) {
        SDL_SetError("Invalid checksum range"); return NULL;
    }
    return copy_ints4(SDL_crc32(seed, (const Uint8 *)buffer + (size_t)offset, (size_t)length), 0, 0, 0);
}

void * idris_sdl3_checksumMurmur3(void * buffer, uint64_t capacity, uint64_t offset, uint64_t length, uint32_t seed)
{
    if (capacity > SIZE_MAX || offset > capacity || length > capacity - offset) {
        SDL_SetError("Invalid checksum range"); return NULL;
    }
    return copy_ints4(SDL_murmur3_32((const Uint8 *)buffer + (size_t)offset, (size_t)length, seed), 0, 0, 0);
}

void * idris_sdl3_clipboardTypes(uint32_t maximum)
{
    return remaining_clipboard_types(maximum);
}

void idris_sdl3_clipboardTypesFree(void * list)
{
    remaining_clipboard_types_free(list);
}

uint32_t idris_sdl3_clipboardTypesCount(void * list)
{
    return ((IdrisClipboardTypes *)list)->count;
}

char * idris_sdl3_clipboardTypesAt(void * list, uint32_t index)
{
    IdrisClipboardTypes *types = list;
    if (index >= types->count) { SDL_SetError("Invalid MIME index"); return NULL; }
    return copy_string(types->items[index]);
}

uint32_t idris_sdl3_clipboardHasMime(const char * mime)
{
    return SDL_HasClipboardData(mime);
}

uint32_t idris_sdl3_clipboardClear(void)
{
    return SDL_ClearClipboardData();
}

void * idris_sdl3_clipboardData(const char * mime, uint64_t maximum)
{
    return remaining_clipboard_data(mime, maximum);
}

void idris_sdl3_clipboardDataFree(void * data)
{
    remaining_clipboard_data_free(data);
}

uint64_t idris_sdl3_clipboardDataSize(void * data)
{
    return ((IdrisClipboardData *)data)->size;
}

uint32_t idris_sdl3_clipboardDataCopy(void * data, void * dest, uint64_t capacity, uint64_t offset)
{
    return remaining_clipboard_copy(data, dest, capacity, offset);
}

char * idris_sdl3_guidNormalize(const char * value)
{
    char result[33];
    SDL_GUID guid = SDL_StringToGUID(value);
    SDL_GUIDToString(guid, result, sizeof(result));
    return copy_string(result);
}

void * idris_sdl3_guidJoystickInfo(const char * value)
{
    Uint16 vendor=0, product=0, version=0, crc=0;
    SDL_GetJoystickGUIDInfo(SDL_StringToGUID(value), &vendor, &product, &version, &crc);
    return copy_ints4(vendor, product, version, crc);
}

void * idris_sdl3_randomBits(uint64_t state)
{
    uint64_t *result = SDL_malloc(2 * sizeof(*result));
    if (!result) return NULL;
    Uint64 native_state = state;
    result[1] = SDL_rand_bits_r(&native_state);
    result[0] = native_state;
    return result;
}

void * idris_sdl3_randomBelow(uint64_t state, uint32_t maximum)
{
    if (!maximum || maximum > INT32_MAX) { SDL_SetError("Invalid random bound"); return NULL; }
    uint64_t *result = SDL_malloc(2 * sizeof(*result));
    if (!result) return NULL;
    Uint64 native_state = state;
    result[1] = (uint32_t)SDL_rand_r(&native_state, (Sint32)maximum);
    result[0] = native_state;
    return result;
}

uint64_t idris_sdl3_randomSnapshot(void * result, uint32_t index)
{
    return ((uint64_t *)result)[index];
}


typedef struct IdrisDirectoryCallback {
    uint32_t (*call)(void *);
} IdrisDirectoryCallback;

static SDL_EnumerationResult SDLCALL forward_directory_entry(void *userdata, const char *dirname, const char *fname)
{
    IdrisDirectoryCallback *callback = userdata;
    IdrisDirectoryEntry entry = { dirname, fname };
    switch (callback->call(&entry)) {
    case 0: return SDL_ENUM_CONTINUE;
    case 1: return SDL_ENUM_SUCCESS;
    default: SDL_SetError("Directory callback requested failure"); return SDL_ENUM_FAILURE;
    }
}

uint32_t idris_sdl3_fsEnumerateDirectory(const char *path, uint32_t (*callback)(void *))
{
    if (!callback) return SDL_SetError("Missing directory callback");
    IdrisDirectoryCallback context = { callback };
    return SDL_EnumerateDirectory(path, forward_directory_entry, &context);
}

uint32_t idris_sdl3_storageEnumerateDirectory(void *storage, const char *path, uint32_t (*callback)(void *))
{
    if (!callback) return SDL_SetError("Missing storage directory callback");
    IdrisDirectoryCallback context = { callback };
    return SDL_EnumerateStorageDirectory(storage, path, forward_directory_entry, &context);
}

uint32_t idris_sdl3_callbackProbe(uint32_t (*callback)(uint32_t), uint32_t value)
{
    return callback(value);
}
