/* Standalone pthread-backed mock of the SDL calls in thread-bridge.c.
 * This checks real bridge ownership and native concurrency, not SDL itself. */
#define _POSIX_C_SOURCE 200809L
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdatomic.h>
#include <stdio.h>
#include <pthread.h>
#include <time.h>
#include <errno.h>

#define SDLCALL
typedef int32_t Sint32;
typedef int (*SDL_ThreadFunction)(void *);
typedef struct {
    SDL_ThreadFunction entry;
    void *userdata;
} IdrisSDLNativeTask;

typedef struct {
    pthread_t id;
    SDL_ThreadFunction entry;
    void *userdata;
    int status;
} SDL_Thread;

typedef _Atomic int SDL_AtomicInt;
typedef struct {
    pthread_mutex_t mutex;
    pthread_cond_t condition;
    unsigned permits;
} SDL_Semaphore;
typedef pthread_once_t SDL_TLSID;
static pthread_key_t tls_key;
static pthread_once_t mock_tls_once = PTHREAD_ONCE_INIT;
static _Atomic unsigned frees;
static bool fail_create;

static bool SDL_SetError(const char *message, ...) { (void)message; return false; }
static void *SDL_calloc(size_t count, size_t size) { return calloc(count, size); }
static void SDL_free(void *ptr) { if (ptr) atomic_fetch_add(&frees, 1); free(ptr); }
static int SDL_GetAtomicInt(SDL_AtomicInt *cell) { return atomic_load(cell); }
static bool SDL_CompareAndSwapAtomicInt(SDL_AtomicInt *cell, int expected, int desired)
{
    return atomic_compare_exchange_strong(cell, &expected, desired);
}
static void SDL_Delay(uint32_t ms)
{
    struct timespec delay = { ms / 1000, (ms % 1000) * 1000000L };
    while (nanosleep(&delay, &delay) == -1 && errno == EINTR) {}
}
static void *thread_main(void *arg)
{
    SDL_Thread *thread = arg;
    thread->status = thread->entry(thread->userdata);
    return NULL;
}
static SDL_Thread *SDL_CreateThread(SDL_ThreadFunction fn, const char *name, void *arg)
{
    (void)name;
    if (fail_create) return NULL;
    SDL_Thread *thread = calloc(1, sizeof(*thread));
    assert(thread);
    thread->entry = fn;
    thread->userdata = arg;
    assert(!pthread_create(&thread->id, NULL, thread_main, thread));
    return thread;
}
static void SDL_WaitThread(SDL_Thread *thread, int *status)
{
    assert(!pthread_join(thread->id, NULL));
    *status = thread->status;
    free(thread);
}
static void SDL_SignalSemaphore(SDL_Semaphore *sem)
{
    assert(!pthread_mutex_lock(&sem->mutex));
    ++sem->permits;
    assert(!pthread_cond_signal(&sem->condition));
    assert(!pthread_mutex_unlock(&sem->mutex));
}
static bool SDL_WaitSemaphoreTimeout(SDL_Semaphore *sem, Sint32 ms)
{
    struct timespec end;
    assert(!clock_gettime(CLOCK_REALTIME, &end));
    end.tv_sec += ms / 1000;
    end.tv_nsec += (ms % 1000) * 1000000L;
    if (end.tv_nsec >= 1000000000L) { ++end.tv_sec; end.tv_nsec -= 1000000000L; }
    assert(!pthread_mutex_lock(&sem->mutex));
    while (!sem->permits) {
        int result = pthread_cond_timedwait(&sem->condition, &sem->mutex, &end);
        if (result == ETIMEDOUT) break;
        assert(!result);
    }
    bool acquired = sem->permits != 0;
    if (acquired) --sem->permits;
    assert(!pthread_mutex_unlock(&sem->mutex));
    return acquired;
}
static void init_tls(void) { assert(!pthread_key_create(&tls_key, SDL_free)); }
static void *SDL_GetTLS(SDL_TLSID *id)
{
    (void)id;
    assert(!pthread_once(&mock_tls_once, init_tls));
    return pthread_getspecific(tls_key);
}
static bool SDL_SetTLS(SDL_TLSID *id, const void *value, void (*destroy)(void *))
{
    (void)id;
    (void)destroy;
    assert(!pthread_once(&mock_tls_once, init_tls));
    return !pthread_setspecific(tls_key, value);
}

#include "../scripts/thread-bridge.c"

static int tls_worker(void *userdata)
{
    assert(userdata);
    assert(!SDL_GetTLS(&idris_thread_local_key));
    assert(set_thread_local(0));
    IdrisThreadLocal *cell = SDL_GetTLS(&idris_thread_local_key);
    assert(cell && cell->present && cell->value == 0);
    assert(set_thread_local(UINT64_MAX));
    assert(cell == SDL_GetTLS(&idris_thread_local_key));
    assert(cell->value == UINT64_MAX);
    return *(int *)userdata;
}

static void destroy_job(IdrisNativeThread *job)
{
    join_native_thread(job);
    SDL_free(job);
}

int main(void)
{
    assert(!start_native_thread("", 0, NULL, 0, 0));
    assert(!start_native_thread("too long", 0, NULL, 60001, 0));
    assert(!start_native_thread("null", 1, NULL, 1, 0));
    IdrisSDLNativeTask missing = { NULL, NULL };
    assert(!start_native_thread("missing", 4, &missing, 0, 0));
    unsigned prior = atomic_load(&frees);
    fail_create = true;
    assert(!start_native_thread("creation fails", 0, NULL, 0, 0));
    assert(atomic_load(&frees) == prior + 1);
    fail_create = false;
    IdrisNativeThread *job = start_native_thread("status", 0, NULL, 0, -123);
    assert(job && join_native_thread(job) == -123);
    assert(!job->thread && join_native_thread(job) == -123);
    destroy_job(job);

    SDL_AtomicInt cell = INT32_MAX;
    assert(add_native_atomic_int(&cell, 1) == INT32_MAX);
    assert(atomic_load(&cell) == INT32_MIN);
    assert(add_native_atomic_int(&cell, -1) == INT32_MIN);
    assert(atomic_load(&cell) == INT32_MAX);
    atomic_store(&cell, 0);
    IdrisNativeThread *a = start_native_thread("a", 1, &cell, 100000, 1);
    IdrisNativeThread *b = start_native_thread("b", 1, &cell, 100000, 1);
    assert(a && b);
    add_native_atomic_int(&cell, 2);
    destroy_job(a);
    destroy_job(b);
    assert(atomic_load(&cell) == 200002);
    assert(!start_native_thread("too many", 1, &cell, 10000001, 1));

    SDL_Semaphore sem = { PTHREAD_MUTEX_INITIALIZER, PTHREAD_COND_INITIALIZER, 0 };
    job = start_native_thread("signal", 2, &sem, 1, 0);
    assert(job && SDL_WaitSemaphoreTimeout(&sem, 5000));
    destroy_job(job);
    job = start_native_thread("wait", 3, &sem, 5000, 0);
    assert(job);
    SDL_SignalSemaphore(&sem);
    assert(join_native_thread(job) == 0);
    destroy_job(job);
    job = start_native_thread("timeout", 3, &sem, 0, 0);
    assert(job && join_native_thread(job) == 1);
    destroy_job(job);
    assert(!pthread_cond_destroy(&sem.condition));
    assert(!pthread_mutex_destroy(&sem.mutex));

    assert(set_thread_local(42));
    int status = -77;
    IdrisSDLNativeTask task = { tls_worker, &status };
    prior = atomic_load(&frees);
    job = start_native_thread("tls", 4, &task, 0, 0);
    assert(job);
    task.entry = NULL; /* Descriptor is copied before the native worker starts. */
    assert(join_native_thread(job) == -77);
    assert(atomic_load(&frees) == prior + 1); /* Worker TLS destructor ran. */
    destroy_job(job);
    IdrisThreadLocal *main_cell = SDL_GetTLS(&idris_thread_local_key);
    assert(main_cell && main_cell->value == 42);
    assert(!pthread_setspecific(tls_key, NULL));
    SDL_free(main_cell);
    assert(!pthread_key_delete(tls_key));
    puts("Native thread bridge mock checks PASSED");
    return 0;
}
