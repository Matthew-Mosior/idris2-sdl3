/* A deliberately deferred mock SDL async backend. Transfers do not touch
 * caller storage until harvested or destroyed. Finishes independent tasks
 * in reverse order while honoring SDL's close ordering contract. */
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <stdarg.h>

typedef enum { SDL_ASYNCIO_COMPLETE, SDL_ASYNCIO_FAILURE, SDL_ASYNCIO_CANCELED } SDL_AsyncIOResult;
typedef enum { SDL_ASYNCIO_TASK_READ, SDL_ASYNCIO_TASK_WRITE, SDL_ASYNCIO_TASK_CLOSE } SDL_AsyncIOTaskType;
typedef struct SDL_AsyncIO { bool closed; } SDL_AsyncIO;
typedef struct {
    SDL_AsyncIO *asyncio;
    SDL_AsyncIOTaskType type;
    SDL_AsyncIOResult result;
    void *buffer;
    uint64_t offset, bytes_requested, bytes_transferred;
    void *userdata;
} SDL_AsyncIOOutcome;
typedef struct MockTask {
    SDL_AsyncIOOutcome out;
    struct MockTask *next;
    bool load;
} MockTask;
typedef struct SDL_AsyncIOQueue { MockTask *head; } SDL_AsyncIOQueue;

static unsigned allocations, open_files, closes, flushes, fail_close;
static bool fail_submit, fail_task, cancel_task;
static unsigned fail_wait;
static char error_text[128];
static uint8_t contents[64];
static size_t file_size;

static void *SDL_malloc(size_t size) { void *p = malloc(size); if (p) ++allocations; return p; }
static void *SDL_calloc(size_t n, size_t size) { void *p = calloc(n,size); if (p) ++allocations; return p; }
static void SDL_free(void *p) { if (p) { assert(allocations); --allocations; free(p); } }
#define SDL_memcpy memcpy
static bool SDL_SetError(const char *format, ...)
{
    va_list args;
    va_start(args, format);
    vsnprintf(error_text, sizeof(error_text), format, args);
    va_end(args);
    return false;
}
static bool SDL_ClearError(void) { error_text[0] = 0; return true; }
static const char *SDL_GetError(void) { return error_text; }
static void SDL_Delay(uint32_t ms) { (void)ms; }
static char *copy_string(const char *s)
{
    if (!s) return NULL;
    char *r = SDL_malloc(strlen(s)+1);
    if (r) strcpy(r,s);
    return r;
}

static SDL_AsyncIOQueue *SDL_CreateAsyncIOQueue(void) { return SDL_calloc(1,sizeof(SDL_AsyncIOQueue)); }
static SDL_AsyncIO *SDL_AsyncIOFromFile(const char *path, const char *mode)
{
    if (!strcmp(path,"missing")) { SDL_SetError("missing"); return NULL; }
    SDL_AsyncIO *file = SDL_calloc(1,sizeof(*file));
    if (file) ++open_files;
    if (mode[0] == 'w') file_size = 0;
    return file;
}
static bool enqueue(SDL_AsyncIO *f, void *buffer, uint64_t offset, uint64_t size,
                    SDL_AsyncIOQueue *q, void *userdata, SDL_AsyncIOTaskType type, bool load)
{
    if (fail_submit) { fail_submit = false; return SDL_SetError("injected submit failure"); }
    MockTask *t = calloc(1,sizeof(*t));
    assert(t);
    t->out = (SDL_AsyncIOOutcome){ f,type,SDL_ASYNCIO_COMPLETE,buffer,offset,size,0,userdata };
    t->next = q->head;
    t->load = load;
    q->head = t;
    return true;
}
static bool SDL_ReadAsyncIO(SDL_AsyncIO *f, void *buffer, uint64_t offset, uint64_t size, SDL_AsyncIOQueue *q, void *userdata)
{
    assert(!f->closed);
    return enqueue(f,buffer,offset,size,q,userdata,SDL_ASYNCIO_TASK_READ,false);
}
static bool SDL_WriteAsyncIO(SDL_AsyncIO *f, void *buffer, uint64_t offset, uint64_t size, SDL_AsyncIOQueue *q, void *userdata)
{
    assert(!f->closed);
    return enqueue(f,buffer,offset,size,q,userdata,SDL_ASYNCIO_TASK_WRITE,false);
}
static bool SDL_CloseAsyncIO(SDL_AsyncIO *f, bool flush, SDL_AsyncIOQueue *q, void *userdata)
{
    assert(!f->closed);
    if (fail_close) { --fail_close; return SDL_SetError("injected close failure"); }
    if (!enqueue(f,NULL,0,0,q,userdata,SDL_ASYNCIO_TASK_CLOSE,false)) return false;
    f->closed = true;
    ++closes;
    if (flush) ++flushes;
    return true;
}
static bool SDL_LoadFileAsync(const char *path, SDL_AsyncIOQueue *q, void *userdata)
{
    if (!strcmp(path,"missing")) return SDL_SetError("missing");
    return enqueue(NULL,NULL,0,0,q,userdata,SDL_ASYNCIO_TASK_READ,true);
}
static bool can_complete(const SDL_AsyncIOQueue *q, const MockTask *task)
{
    if (task->out.type != SDL_ASYNCIO_TASK_CLOSE) return true;
    for (const MockTask *t=q->head; t; t=t->next)
        if (t != task && t->out.asyncio == task->out.asyncio) return false;
    return true;
}
static bool SDL_GetAsyncIOResult(SDL_AsyncIOQueue *q, SDL_AsyncIOOutcome *out)
{
    MockTask **slot=&q->head;
    while (*slot && !can_complete(q,*slot)) slot=&(*slot)->next;
    if (!*slot) return false;
    MockTask *t=*slot;
    *slot=t->next;
    *out=t->out;
    bool failed = fail_task && out->type != SDL_ASYNCIO_TASK_CLOSE;
    bool canceled = cancel_task && out->type != SDL_ASYNCIO_TASK_CLOSE;
    if (failed || canceled) {
        fail_task = cancel_task = false;
        out->result = failed ? SDL_ASYNCIO_FAILURE : SDL_ASYNCIO_CANCELED;
        if (failed) SDL_SetError("injected worker failure");
    } else if (t->load) {
        out->buffer=SDL_malloc(file_size+1);
        memcpy(out->buffer,contents,file_size);
        ((uint8_t *)out->buffer)[file_size]=0;
        out->bytes_requested=out->bytes_transferred=file_size;
    } else if (out->type == SDL_ASYNCIO_TASK_READ) {
        uint64_t n=out->offset >= file_size ? 0 : file_size-out->offset;
        if (n>out->bytes_requested) n=out->bytes_requested;
        if (n) memcpy(out->buffer,contents+out->offset,n);
        out->bytes_transferred=n;
    } else if (out->type == SDL_ASYNCIO_TASK_WRITE) {
        assert(out->offset+out->bytes_requested <= sizeof(contents));
        memcpy(contents+out->offset,out->buffer,out->bytes_requested);
        out->bytes_transferred=out->bytes_requested;
        if (out->offset+out->bytes_requested>file_size) file_size=out->offset+out->bytes_requested;
    } else {
        assert(out->asyncio->closed);
        SDL_free(out->asyncio);
        --open_files;
    }
    free(t);
    return true;
}
static bool SDL_WaitAsyncIOResult(SDL_AsyncIOQueue *q, SDL_AsyncIOOutcome *out, int32_t timeout)
{
    (void)timeout;
    if (fail_wait) { --fail_wait; return SDL_SetError("injected wait failure"); }
    return SDL_GetAsyncIOResult(q,out);
}
static void SDL_DestroyAsyncIOQueue(SDL_AsyncIOQueue *q)
{
    while (q->head) {
        /* A convenience load's buffer is owned by the queue if unharvested. */
        SDL_AsyncIOOutcome out;
        assert(SDL_GetAsyncIOResult(q,&out));
        if (!out.asyncio && out.type == SDL_ASYNCIO_TASK_READ) SDL_free(out.buffer);
    }
    SDL_free(q);
}

#include "../scripts/async-bridge.c"

int main(void)
{
    assert(!async_queue_create(0,4,1));
    assert(!async_queue_create(1,UINT64_MAX,1));
    IdrisAsyncQueue *q=async_queue_create(3,4,1);
    assert(q);
    assert(!async_file_open(q,"missing",0));
    uint64_t f=async_file_open(q,"file",1);
    assert(f && !async_file_open(q,"file",0));
    uint8_t a[]={1,2}, b[]={3,4};
    uint64_t first=async_submit_transfer(q,f,1,0,2,a);
    uint64_t second=async_submit_transfer(q,f,1,2,2,b);
    a[0]=99; b[0]=99;
    assert(first && second && q->count==2 && q->bytes==4);
    assert(!async_submit_transfer(q,f,1,4,1,a));
    assert(!async_submit_transfer(q,f,0,0,1,NULL));
    fail_close=1;
    assert(!async_submit_close(q,f,true) && *async_file_slot(q,f));
    uint64_t close=async_submit_close(q,f,true);
    assert(close && !*async_file_slot(q,f) && !async_submit_close(q,f,false));
    IdrisAsyncTask *t=async_take(q,0);
    assert(t && t->id==second && t->transferred==2 && q->bytes==4);
    async_release(q,t);
    t=async_take(q,0);
    assert(t && t->id==first && t->transferred==2);
    async_release(q,t);
    t=async_take(q,0);
    assert(t && t->id==close && t->kind==2);
    async_release(q,t);
    assert(!q->count && !q->bytes && !open_files && flushes==1);
    assert(!async_take(q,0) && !q->take_failed);
    fail_wait=true;
    assert(!async_take(q,1) && q->take_failed);

    f=async_file_open(q,"file",0);
    assert(f && !async_submit_transfer(q,f,1,0,1,a));
    fail_submit=true;
    unsigned before=allocations;
    assert(!async_submit_transfer(q,f,0,0,4,NULL));
    assert(allocations==before && !q->count && !q->bytes);
    assert(!async_submit_transfer(q,f,0,UINT64_MAX,2,NULL));
    uint64_t read=async_submit_transfer(q,f,0,0,4,NULL);
    assert(read);
    t=async_take(q,1);
    assert(t && t->id==read && t->result==0);
    uint8_t dest[5]={0};
    assert(!async_copy_read(t,3,dest,5,0,2));
    assert(!async_copy_read(t,0,dest,5,4,2));
    assert(async_copy_read(t,0,dest,5,1,4));
    assert(!memcmp(dest+1,(uint8_t[]){1,2,3,4},4));
    async_release(q,t);
    read=async_submit_transfer(q,f,0,3,4,NULL);
    t=async_take(q,0);
    assert(t && t->id==read && t->transferred==1 && t->requested==4);
    async_release(q,t);
    fail_task=true;
    assert(async_submit_transfer(q,f,0,0,1,NULL));
    t=async_take(q,1);
    assert(t && t->result==1 && t->diagnostic && !async_copy_read(t,0,dest,5,0,0));
    async_release(q,t);
    cancel_task=true;
    assert(async_submit_transfer(q,f,0,0,1,NULL));
    t=async_take(q,1);
    assert(t && t->result==2);
    async_release(q,t);
    uint64_t load=async_submit_load(q,"file");
    t=async_take(q,0);
    assert(t && t->id==load && t->kind==3 && t->transferred==4 && !q->bytes);
    assert(async_copy_read(t,2,dest,5,0,2) && dest[0]==3 && dest[1]==4);
    async_release(q,t);
    fail_close=1; /* Cleanup retries a failed close submission. */
    assert(async_queue_destroy(q));
    assert(!allocations && !open_files);

    q=async_queue_create(1,4,1);
    f=async_file_open(q,"file",2);
    assert(async_submit_transfer(q,f,1,0,2,a));
    assert(async_queue_destroy(q) && contents[0]==99);
    assert(!allocations && !open_files);
    q=async_queue_create(2,4,1);
    f=async_file_open(q,"file",0);
    assert(async_submit_transfer(q,f,0,0,2,NULL));
    fail_task=true;
    assert(!async_queue_destroy(q)); /* Unobserved worker failure. */
    assert(!allocations && !open_files);
    q=async_queue_create(2,4,1);
    f=async_file_open(q,"file",0);
    assert(async_submit_transfer(q,f,0,0,2,NULL));
    assert(async_submit_load(q,"file"));
    fail_wait=2;
    assert(!async_queue_destroy(q)); /* Wait error is retained through cleanup. */
    assert(!allocations && !open_files);
    puts("Native async queue bridge mock checks PASSED");
    return 0;
}
