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
