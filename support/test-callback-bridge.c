/* Standalone mock of SDL registration/locking APIs, not an SDL runtime test.
 * Compiles the same callback bridge used by the generated native shim. */
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdatomic.h>
#include <stdio.h>
#include <string.h>
#include <pthread.h>

#define SDLCALL
#define SDL_EVENT_LAST 0xffffu
typedef struct { uint32_t type; struct { uint64_t timestamp; } common; } SDL_Event;
typedef bool (*SDL_EventFilter)(void *, SDL_Event *);
typedef int SDL_LogPriority;
typedef void (*SDL_LogOutputFunction)(void *, int, SDL_LogPriority, const char *);
typedef struct SDL_AudioStream SDL_AudioStream;
typedef void (*SDL_AudioStreamCallback)(void *, SDL_AudioStream *, int, int);
struct SDL_AudioStream {
    SDL_AudioStreamCallback get, put;
    void *get_data, *put_data;
};
typedef _Atomic int SDL_SpinLock;

static SDL_EventFilter mock_watch, mock_filter;
static void *mock_watch_data, *mock_filter_data;
static SDL_LogOutputFunction mock_log;
static void *mock_log_data;
static bool SDL_SetError(const char *message, ...) { (void)message; return false; }
static void *SDL_calloc(size_t n, size_t size) { return calloc(n, size); }
static void SDL_free(void *ptr) { free(ptr); }
static bool SDL_TryLockSpinlock(SDL_SpinLock *lock) {
    int expected = 0;
    return atomic_compare_exchange_strong(lock, &expected, 1);
}
static void SDL_LockSpinlock(SDL_SpinLock *lock)
{
    while (!SDL_TryLockSpinlock(lock)) {}
}
static void SDL_UnlockSpinlock(SDL_SpinLock *lock) { atomic_store(lock, 0); }
static bool SDL_AddEventWatch(SDL_EventFilter filter, void *data)
{
    mock_watch = filter;
    mock_watch_data = data;
    return true;
}
static void SDL_RemoveEventWatch(SDL_EventFilter filter, void *data)
{
    if (mock_watch == filter && mock_watch_data == data) { mock_watch = NULL; mock_watch_data = NULL; }
}
static void SDL_GetLogOutputFunction(SDL_LogOutputFunction *fn, void **data)
{
    *fn = mock_log; *data = mock_log_data;
}
static void SDL_SetLogOutputFunction(SDL_LogOutputFunction fn, void *data)
{
    mock_log = fn; mock_log_data = data;
}
static bool SDL_SetAudioStreamGetCallback(SDL_AudioStream *stream, SDL_AudioStreamCallback fn, void *data)
{
    stream->get = fn; stream->get_data = data; return true;
}
static bool SDL_SetAudioStreamPutCallback(SDL_AudioStream *stream, SDL_AudioStreamCallback fn, void *data)
{
    stream->put = fn; stream->put_data = data; return true;
}
static bool SDL_GetEventFilter(SDL_EventFilter *fn, void **data)
{
    *fn = mock_filter; *data = mock_filter_data; return mock_filter != NULL;
}
static void SDL_SetEventFilter(SDL_EventFilter fn, void *data)
{
    mock_filter = fn; mock_filter_data = data;
}

#include "../scripts/callback-bridge.c"

typedef struct StressInput {
    SDL_EventFilter saved_callback;
    void *saved_cookie;
    _Atomic bool start, started, stop;
} StressInput;

static void *producer(void *arg)
{
    StressInput *input = arg;
    SDL_Event event = { .type = 42, .common = { .timestamp = 99 } };
    while (!atomic_load(&input->start)) {}
    input->saved_callback(input->saved_cookie, &event);
    atomic_store(&input->started, true);
    while (!atomic_load(&input->stop))
        input->saved_callback(input->saved_cookie, &event);
    /* Simulate an invocation that was delayed past deregistration. */
    input->saved_callback(input->saved_cookie, &event);
    return NULL;
}

static void previous_log(void *data, int category, SDL_LogPriority priority, const char *message)
{
    (void)data; (void)category; (void)priority; (void)message;
}

int main(void)
{
    assert(!callback_open(0, NULL, 0));
    assert(!callback_open(0, NULL, IDRIS_CALLBACK_MAX_CAPACITY + 1));
    IdrisCallbackQueue *q = callback_open(0, NULL, 2);
    assert(q);
    SDL_Event e = { .type = 42, .common = { .timestamp = 99 } };
    mock_watch(mock_watch_data, &e);
    e.common.timestamp = 100;
    mock_watch(mock_watch_data, &e);
    mock_watch(mock_watch_data, &e);
    uint64_t *stats = callback_stats(q);
    assert(stats[0] == 2 && stats[1] == 1);
    assert(callback_pop(q)->timestamp == 99);
    assert(callback_pop(q)->timestamp == 100);
    assert(!callback_pop(q));

    uint32_t drops = atomic_load(&callback_contention);
    SDL_LockSpinlock(&callback_lock);
    mock_watch(mock_watch_data, &e);
    SDL_UnlockSpinlock(&callback_lock);
    assert(atomic_load(&callback_contention) == drops + 1);
    assert(!callback_pop(q));

    StressInput input = { .saved_callback = mock_watch, .saved_cookie = mock_watch_data };
    pthread_t thread;
    assert(!pthread_create(&thread, NULL, producer, &input));
    atomic_store(&input.start, true);
    while (!atomic_load(&input.started)) {}
    for (int i = 0; i < 5000; ++i) (void)callback_pop(q);
    assert(callback_close(q));
    q = callback_open(0, NULL, 2);
    assert(q && callback_cookie(q) != input.saved_cookie);
    atomic_store(&input.stop, true);
    assert(!pthread_join(thread, NULL));
    assert(!callback_pop(q));
    assert(callback_close(q));

    /* Exhaustion, reuse and no aliasing of registration cookies. */
    IdrisCallbackQueue *all[IDRIS_CALLBACK_SLOTS];
    for (size_t i = 0; i < IDRIS_CALLBACK_SLOTS; ++i) {
        all[i] = callback_open(0, NULL, 1);
        assert(all[i]);
    }
    assert(!callback_open(0, NULL, 1));
    for (size_t i = 0; i < IDRIS_CALLBACK_SLOTS; ++i) assert(callback_close(all[i]));

    int userdata = 7;
    SDL_SetLogOutputFunction(previous_log, &userdata);
    q = callback_open(1, NULL, 2);
    assert(q && !callback_open(1, NULL, 2));
    char text[520];
    memset(text, 'x', 510);
    memcpy(text + 510, "\xc3\xa9tail", 7);
    mock_log(mock_log_data, 2, 4, text);
    memset(text, 0, sizeof(text));
    IdrisCallbackNotice *notice = callback_pop(q);
    assert(notice && notice->first == 2 && notice->code == 4);
    assert(notice->truncated && strlen(notice->text) == 510);
    assert(callback_close(q));
    assert(mock_log == previous_log && mock_log_data == &userdata);
    q = callback_open(1, NULL, 1);
    assert(q);
    SDL_SetLogOutputFunction(previous_log, NULL);
    assert(!callback_close(q));
    assert(mock_log == previous_log && mock_log_data == NULL);

    SDL_AudioStream stream = {0};
    IdrisCallbackQueue *get = callback_open(2, &stream, 2);
    IdrisCallbackQueue *put = callback_open(3, &stream, 2);
    assert(get && put && !callback_open(2, &stream, 2));
    stream.get(stream.get_data, &stream, 4, 8);
    stream.put(stream.put_data, &stream, 6, 10);
    notice = callback_pop(get);
    assert(notice && notice->first == 4 && notice->second == 8);
    notice = callback_pop(put);
    assert(notice && notice->first == 6 && notice->second == 10);
    assert(callback_close(get) && callback_close(put));
    assert(!stream.get && !stream.put);

    assert(callback_filter_open(0, 42));
    assert(!mock_filter(mock_filter_data, &e));
    assert(!callback_filter_open(1, 42));
    assert(callback_filter_close());
    assert(callback_filter_open(1, 42));
    assert(mock_filter(mock_filter_data, &e));
    e.type = 43;
    assert(!mock_filter(mock_filter_data, &e));
    assert(callback_filter_close());
    puts("PASS: native callback bridge mock (concurrency, late cookies, bounds, log restoration, audio and filters)");
    return 0;
}
