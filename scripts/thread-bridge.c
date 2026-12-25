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
