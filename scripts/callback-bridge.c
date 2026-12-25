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
