#define SDL_MAIN_HANDLED
#include <SDL3/SDL_main.h>
#include "sdl3-idris.h"
#include <assert.h>
#include <stdio.h>
#include <string.h>

static uint32_t increment(uint32_t value)
{
    return value + 1;
}


static size_t SDLCALL io_not_ready(void *userdata, void *ptr, size_t size, SDL_IOStatus *status)
{
    (void)userdata; (void)ptr; (void)size;
    *status = SDL_IO_STATUS_NOT_READY;
    return 0;
}

static bool SDLCALL io_close_failure(void *userdata)
{
    unsigned *calls = userdata;
    ++*calls;
    return SDL_SetError("Intentional close failure");
}

static void io_checks(void)
{
    uint8_t backing[16] = {0};
    uint8_t bytes[4] = { 11, 22, 33, 44 };
    uint8_t result[8];
    assert(!idris_sdl3_ioFromFile("", 0));
    assert(!idris_sdl3_ioFromFile("ignored", 6));
    assert(!idris_sdl3_ioFromMemory(backing, 0, 0));
    assert(idris_sdl3_ioSameMemory(backing, backing));
    assert(!idris_sdl3_ioSameMemory(backing, bytes));
    void *stream = idris_sdl3_ioFromMemory(backing, sizeof(backing), 0);
    assert(stream && idris_sdl3_ioSize(stream) == 16 && idris_sdl3_ioTell(stream) == 0);
    assert(idris_sdl3_ioWrite(stream, bytes, sizeof(bytes), 1, 3) == 3);
    assert(idris_sdl3_ioWrite(stream, bytes, sizeof(bytes), 3, 2) == 0);
    assert(idris_sdl3_ioTell(stream) == 3);
    assert(idris_sdl3_ioSeek(stream, INT64_MAX, 1) == -1);
    assert(idris_sdl3_ioSeek(stream, 0, 3) == -1);
    assert(idris_sdl3_ioSeek(stream, 0, 0) == 0);
    assert(idris_sdl3_ioRead(stream, bytes, sizeof(bytes), 0, 3) == 3);
    assert(bytes[0] == 22 && bytes[1] == 33 && bytes[2] == 44);
    assert(idris_sdl3_ioSeek(stream, -2, 2) == 14);
    assert(idris_sdl3_ioRead(stream, bytes, sizeof(bytes), 0, 4) == 2);
    assert(idris_sdl3_ioRead(stream, bytes, sizeof(bytes), 0, 4) == 0);
    assert(idris_sdl3_ioStatus(stream) == 2);
    assert(idris_sdl3_ioRead(stream, bytes, sizeof(bytes), 4, 0) == 0);
    assert(idris_sdl3_ioStatus(stream) == 2);
    assert(!idris_sdl3_ioReadScalar(stream, 1, 0, result));
    assert(idris_sdl3_ioSeek(stream, -1, 2) == 15);
    assert(idris_sdl3_ioWrite(stream, bytes, sizeof(bytes), 0, 4) == 1);
    assert(idris_sdl3_ioClose(stream));
    assert(backing[0] == 22);
    stream = idris_sdl3_ioFromMemory(backing, sizeof(backing), 1);
    assert(stream && idris_sdl3_ioWrite(stream, bytes, sizeof(bytes), 0, 1) == 0);
    assert(idris_sdl3_ioStatus(stream) == 4);
    assert(idris_sdl3_ioClose(stream));

    stream = idris_sdl3_ioFromDynamicMemory();
    assert(stream && idris_sdl3_ioSize(stream) == 0);
    assert(idris_sdl3_ioWriteScalar(stream, 1, 0, UINT8_MAX));
    assert(idris_sdl3_ioWriteScalar(stream, 2, 1, 0x1234));
    assert(idris_sdl3_ioWriteScalar(stream, 2, 0, 0x1234));
    assert(idris_sdl3_ioWriteScalar(stream, 4, 1, UINT32_MAX));
    assert(idris_sdl3_ioWriteScalar(stream, 8, 0, UINT64_MAX));
    assert(!idris_sdl3_ioWriteScalar(stream, 3, 0, 0));
    assert(idris_sdl3_ioSize(stream) == 17);
    assert(idris_sdl3_ioSeek(stream, 1, 0) == 1);
    assert(idris_sdl3_ioRead(stream, bytes, sizeof(bytes), 0, 4) == 4);
    const uint8_t expected[4] = { 0x12, 0x34, 0x34, 0x12 };
    assert(memcmp(bytes, expected, 4) == 0);
    assert(idris_sdl3_ioSeek(stream, 0, 0) == 0);
    assert(idris_sdl3_ioReadScalar(stream, 1, 0, result) && idris_sdl3_ioScalarValue(result) == UINT8_MAX);
    assert(idris_sdl3_ioReadScalar(stream, 2, 1, result) && idris_sdl3_ioScalarValue(result) == 0x1234);
    assert(idris_sdl3_ioReadScalar(stream, 2, 0, result) && idris_sdl3_ioScalarValue(result) == 0x1234);
    assert(idris_sdl3_ioReadScalar(stream, 4, 1, result) && idris_sdl3_ioScalarValue(result) == UINT32_MAX);
    assert(idris_sdl3_ioReadScalar(stream, 8, 0, result) && idris_sdl3_ioScalarValue(result) == UINT64_MAX);
    assert(!idris_sdl3_ioReadScalar(stream, 8, 0, result));
    assert(!idris_sdl3_ioReadScalar(stream, 3, 0, result));
    assert(idris_sdl3_ioClose(stream));

    /* A test-only SDL interface exercises status and close failures. */
    SDL_IOStreamInterface iface;
    SDL_INIT_INTERFACE(&iface);
    iface.read = io_not_ready;
    iface.close = io_close_failure;
    unsigned calls = 0;
    stream = SDL_OpenIO(&iface, &calls);
    assert(stream);
    assert(idris_sdl3_ioRead(stream, bytes, sizeof(bytes), 0, 4) == 0);
    assert(idris_sdl3_ioStatus(stream) == 3);
    assert(!idris_sdl3_ioClose(stream));
    assert(calls == 1);
}

static uint32_t fs_callback_count, fs_callback_mode;
static bool fs_saw_alpha, fs_saw_sub;

static uint32_t fs_callback(void *entry)
{
    char *dirname = idris_sdl3_fsEntryDirectory(entry);
    char *name = idris_sdl3_fsEntryName(entry);
    assert(dirname && name && *dirname && *name);
    size_t n = strlen(dirname);
    assert(dirname[n-1] == '/' || dirname[n-1] == '\\');
    ++fs_callback_count;
    if (!strcmp(name, "alpha.txt")) fs_saw_alpha = true;
    if (!strcmp(name, "sub")) fs_saw_sub = true;
    idris_sdl3_freeString(dirname);
    idris_sdl3_freeString(name);
    return fs_callback_mode;
}

static void fs_write_fixture(const char *path, uint32_t value)
{
    void *stream = idris_sdl3_ioFromFile(path, 1);
    assert(stream);
    assert(idris_sdl3_ioWriteScalar(stream, 4, 1, value));
    assert(idris_sdl3_ioClose(stream));
}

static void filesystem_checks(void)
{
    char *cwd = idris_sdl3_fsCurrentDirectory();
    assert(cwd && *cwd);
    void *info = idris_sdl3_fsPathInfo(cwd);
    assert(info && idris_sdl3_fsPathType(info) == 2);
    idris_sdl3_free(info);
    idris_sdl3_freeString(cwd);
    char *base = idris_sdl3_fsBasePath();
    if (base) {
        assert(*base);
        idris_sdl3_freeString(base);
        base = idris_sdl3_fsBasePath();
        assert(base && *base);
        idris_sdl3_freeString(base);
    }
    char *home = idris_sdl3_fsUserFolder(0);
    if (home) { assert(*home); idris_sdl3_freeString(home); }
    assert(!idris_sdl3_fsUserFolder(UINT32_MAX));

    /* Use a fresh fixture inside the trusted test working directory. */
    SDL_Time now;
    assert(SDL_GetCurrentTime(&now));
    char root[128], sub[160], leaf[192], alpha[192], upper[192], renamed[192], copied[192], missing[192];
    snprintf(root, sizeof(root), "sdl3-fs-native-%lld-%llu",
        (long long)now, (unsigned long long)SDL_GetPerformanceCounter());
    assert(!idris_sdl3_fsPathExists(root));
    snprintf(sub, sizeof(sub), "%s/sub", root);
    snprintf(leaf, sizeof(leaf), "%s/leaf.bin", sub);
    snprintf(alpha, sizeof(alpha), "%s/alpha.txt", root);
    snprintf(upper, sizeof(upper), "%s/BETA.TXT", root);
    snprintf(copied, sizeof(copied), "%s/copy.dat", root);
    snprintf(renamed, sizeof(renamed), "%s/renamed.dat", root);
    snprintf(missing, sizeof(missing), "%s/missing", root);
    assert(idris_sdl3_fsCreateDirectory(sub));
    assert(idris_sdl3_fsCreateDirectory(sub));
    assert(idris_sdl3_fsPathExists(root));
    assert(!idris_sdl3_fsPathInfo(missing));
    fs_write_fixture(alpha, 0x12345678);
    fs_write_fixture(upper, 0xabcdef01);
    fs_write_fixture(leaf, 42);
    info = idris_sdl3_fsPathInfo(alpha);
    assert(info && idris_sdl3_fsPathType(info) == 1 && idris_sdl3_fsPathSize(info) == 4);
    (void)idris_sdl3_fsPathCreated(info);
    (void)idris_sdl3_fsPathModified(info);
    (void)idris_sdl3_fsPathAccessed(info);
    idris_sdl3_free(info);
    assert(!idris_sdl3_fsCreateDirectory(alpha));
    assert(!idris_sdl3_fsRemovePath(root));
    assert(!idris_sdl3_fsCopyFile(alpha, alpha));
    assert(idris_sdl3_fsCopyFile(alpha, copied));
    assert(idris_sdl3_fsRenamePath(copied, renamed));
    assert(!idris_sdl3_fsPathExists(copied));
    void *stream = idris_sdl3_ioFromFile(renamed, 0);
    uint8_t scalar[8];
    assert(stream && idris_sdl3_ioReadScalar(stream, 4, 1, scalar));
    assert(idris_sdl3_ioScalarValue(scalar) == 0x12345678);
    assert(idris_sdl3_ioClose(stream));

    fs_callback_count = fs_callback_mode = 0;
    fs_saw_alpha = fs_saw_sub = false;
    assert(idris_sdl3_fsEnumerateDirectory(root, fs_callback));
    assert(fs_callback_count == 4 && fs_saw_alpha && fs_saw_sub);
    fs_callback_count = 0; fs_callback_mode = 1;
    assert(idris_sdl3_fsEnumerateDirectory(root, fs_callback) && fs_callback_count == 1);
    fs_callback_count = 0; fs_callback_mode = 2;
    assert(!idris_sdl3_fsEnumerateDirectory(root, fs_callback) && fs_callback_count == 1);
    fs_callback_count = fs_callback_mode = 0;
    assert(!idris_sdl3_fsEnumerateDirectory(missing, fs_callback) && fs_callback_count == 0);
    assert(!idris_sdl3_fsEnumerateDirectory(root, NULL));

    void *glob = idris_sdl3_fsGlob(root, "*.txt", 1, 0);
    assert(glob && idris_sdl3_fsGlobCount(glob) == 1);
    char *name = idris_sdl3_fsGlobAt(glob, 0);
    assert(name && !strcmp(name, "alpha.txt"));
    idris_sdl3_freeString(name);
    assert(!idris_sdl3_fsGlobAt(glob, 1));
    idris_sdl3_fsDestroyGlob(glob);
    glob = idris_sdl3_fsGlob(root, "*.txt", 1, 1);
    assert(glob && idris_sdl3_fsGlobCount(glob) == 2);
    idris_sdl3_fsDestroyGlob(glob);
    glob = idris_sdl3_fsGlob(root, "sub/*.bin", 1, 0);
    assert(glob && idris_sdl3_fsGlobCount(glob) == 1);
    name = idris_sdl3_fsGlobAt(glob, 0);
    assert(name && (!strcmp(name, "sub/leaf.bin") || !strcmp(name, "sub\\leaf.bin")));
    idris_sdl3_freeString(name);
    idris_sdl3_fsDestroyGlob(glob);
    glob = idris_sdl3_fsGlob(root, "*.nomatch", 1, 0);
    assert(glob && idris_sdl3_fsGlobCount(glob) == 0);
    idris_sdl3_fsDestroyGlob(glob);
    glob = idris_sdl3_fsGlob(root, "", 0, 0);
    assert(glob && idris_sdl3_fsGlobCount(glob) >= 4);
    idris_sdl3_fsDestroyGlob(glob);
    assert(idris_sdl3_fsRemovePath(leaf));
    assert(idris_sdl3_fsRemovePath(sub));
    assert(idris_sdl3_fsRemovePath(alpha));
    assert(idris_sdl3_fsRemovePath(upper));
    assert(idris_sdl3_fsRemovePath(renamed));
    assert(idris_sdl3_fsRemovePath(root));
    assert(!idris_sdl3_fsPathExists(root));
}

static uint32_t storage_callback_count, storage_callback_mode;

static uint32_t storage_callback(void *entry)
{
    char *dir = idris_sdl3_fsEntryDirectory(entry);
    char *name = idris_sdl3_fsEntryName(entry);
    assert(dir && name && *name);
    assert(!strcmp(dir, "saves/"));
    ++storage_callback_count;
    idris_sdl3_freeString(dir);
    idris_sdl3_freeString(name);
    return storage_callback_mode;
}

static void storage_checks(void)
{
    SDL_Time now;
    assert(SDL_GetCurrentTime(&now));
    char root[128];
    snprintf(root, sizeof(root), "sdl3-storage-native-%lld-%llu",
        (long long)now, (unsigned long long)SDL_GetPerformanceCounter());
    assert(!idris_sdl3_fsPathExists(root));
    assert(idris_sdl3_fsCreateDirectory(root));
    void *storage = idris_sdl3_storageOpenFile(root);
    assert(storage && idris_sdl3_storageReady(storage));
    (void)idris_sdl3_storageSpaceRemaining(storage);
    assert(idris_sdl3_storageCreateDirectory(storage, "saves"));
    uint8_t data[] = {0x12, 0x34, 0x00, 0xff};
    assert(idris_sdl3_storageWriteFile(storage, "saves/slot.bin", data, sizeof(data)));
    assert(idris_sdl3_storageWriteFile(storage, "empty.bin", data, 0));
    void *size = idris_sdl3_storageFileSize(storage, "empty.bin");
    assert(size && idris_sdl3_storageSizeValue(size) == 0);
    idris_sdl3_free(size);
    assert(idris_sdl3_storageReadFile(storage, "empty.bin", data, 0));
    size = idris_sdl3_storageFileSize(storage, "saves/slot.bin");
    assert(size && idris_sdl3_storageSizeValue(size) == sizeof(data));
    idris_sdl3_free(size);
    assert(!idris_sdl3_storageFileSize(storage, "missing"));
    uint8_t bytes[4] = {0};
    assert(!idris_sdl3_storageReadFile(storage, "saves/slot.bin", bytes, 3));
    assert(idris_sdl3_storageReadFile(storage, "saves/slot.bin", bytes, sizeof(bytes)));
    assert(!memcmp(data, bytes, sizeof(data)));
    void *info = idris_sdl3_storagePathInfo(storage, "saves/slot.bin");
    assert(info && idris_sdl3_fsPathType(info) == 1 && idris_sdl3_fsPathSize(info) == sizeof(data));
    idris_sdl3_free(info);
    assert(!idris_sdl3_storagePathExists(storage, "missing"));
    assert(idris_sdl3_storageCopyFile(storage, "saves/slot.bin", "saves/copy.bin"));
    assert(idris_sdl3_storageRenamePath(storage, "saves/copy.bin", "saves/BACKUP.BIN"));
    assert(!idris_sdl3_storageCopyFile(storage, "saves/slot.bin", "saves/slot.bin"));
    storage_callback_count = storage_callback_mode = 0;
    assert(idris_sdl3_storageEnumerateDirectory(storage, "saves", storage_callback));
    assert(storage_callback_count == 2);
    storage_callback_count = 0; storage_callback_mode = 1;
    assert(idris_sdl3_storageEnumerateDirectory(storage, "saves", storage_callback));
    assert(storage_callback_count == 1);
    storage_callback_count = 0; storage_callback_mode = 2;
    assert(!idris_sdl3_storageEnumerateDirectory(storage, "saves", storage_callback));
    assert(storage_callback_count == 1);
    assert(!idris_sdl3_storageEnumerateDirectory(storage, "saves", NULL));
    void *glob = idris_sdl3_storageGlob(storage, "saves", "*.bin", 1, 0);
    assert(glob && idris_sdl3_fsGlobCount(glob) == 1);
    idris_sdl3_fsDestroyGlob(glob);
    glob = idris_sdl3_storageGlob(storage, "", "saves/*.bin", 1, 1);
    assert(glob && idris_sdl3_fsGlobCount(glob) == 2);
    char *match = idris_sdl3_fsGlobAt(glob, 0);
    assert(match && *match);
    idris_sdl3_freeString(match);
    idris_sdl3_fsDestroyGlob(glob);
    assert(idris_sdl3_storageClose(storage));

    /* Title storage is read-only and should see the persisted files. */
    storage = idris_sdl3_storageOpenTitle(root, 1, 0);
    assert(storage && idris_sdl3_storageReady(storage));
    assert(idris_sdl3_storageReadFile(storage, "saves/slot.bin", bytes, sizeof(bytes)));
    assert(!memcmp(data, bytes, sizeof(data)));
    assert(!idris_sdl3_storageWriteFile(storage, "saves/slot.bin", data, sizeof(data)));
    assert(idris_sdl3_storageClose(storage));

    storage = idris_sdl3_storageOpenFile(root);
    assert(storage && idris_sdl3_storageReady(storage));
    assert(idris_sdl3_storageRemovePath(storage, "saves/slot.bin"));
    assert(idris_sdl3_storageRemovePath(storage, "saves/BACKUP.BIN"));
    assert(idris_sdl3_storageRemovePath(storage, "empty.bin"));
    assert(idris_sdl3_storageRemovePath(storage, "saves"));
    assert(idris_sdl3_storageClose(storage));
    assert(idris_sdl3_fsRemovePath(root));
}

typedef struct CallbackThreadInput {
    uint32_t event_type;
    uint32_t count;
} CallbackThreadInput;

static int SDLCALL callback_thread(void *userdata)
{
    CallbackThreadInput *input = userdata;
    for (uint32_t i = 0; i < input->count; ++i) {
        SDL_Event event = {0};
        event.type = input->event_type;
        if (!SDL_PushEvent(&event)) return 1;
    }
    SDL_LogCritical(SDL_LOG_CATEGORY_APPLICATION, "%s", "foreign thread café");
    return 0;
}

static void retained_callback_checks(void)
{
    assert(SDL_InitSubSystem(SDL_INIT_EVENTS));
    SDL_FlushEvents(SDL_EVENT_FIRST, SDL_EVENT_LAST);
    uint32_t code = SDL_RegisterEvents(1);
    assert(code >= SDL_EVENT_USER && code < SDL_EVENT_LAST);
    assert(!idris_sdl3_callbackOpenWatch(0));
    assert(!idris_sdl3_callbackOpenWatch(4097));
    void *watch = idris_sdl3_callbackOpenWatch(2);
    void *other = idris_sdl3_callbackOpenWatch(4);
    assert(watch && other);
    SDL_LogOutputFunction old_log = NULL, current_log = NULL;
    void *old_data = NULL, *current_data = NULL;
    SDL_GetLogOutputFunction(&old_log, &old_data);
    void *logs = idris_sdl3_callbackOpenLog(4);
    assert(logs && !idris_sdl3_callbackOpenLog(1));
    CallbackThreadInput input = {code, 3};
    SDL_Thread *thread = SDL_CreateThread(callback_thread, "callback-test", &input);
    assert(thread);
    int status = -1;
    SDL_WaitThread(thread, &status);
    assert(status == 0);
    void *stats = idris_sdl3_callbackStats(watch);
    assert(idris_sdl3_callbackStatAt(stats, 0) == 2);
    assert(idris_sdl3_callbackStatAt(stats, 1) == 1);
    for (int i = 0; i < 2; ++i) {
        void *notice = idris_sdl3_callbackPop(watch);
        assert(notice && idris_sdl3_callbackCode(notice) == code);
        (void)idris_sdl3_callbackTimestamp(notice);
    }
    assert(!idris_sdl3_callbackPop(watch));
    assert(idris_sdl3_callbackStatAt(idris_sdl3_callbackStats(other), 0) == 3);
    assert(idris_sdl3_countEvents(code, code) == 3);
    void *notice = idris_sdl3_callbackPop(logs);
    assert(notice);
    char *msg = idris_sdl3_callbackText(notice);
    assert(msg && !strcmp(msg, "foreign thread café"));
    idris_sdl3_freeString(msg);
    assert(idris_sdl3_callbackClose(logs));
    SDL_GetLogOutputFunction(&current_log, &current_data);
    assert(current_log == old_log && current_data == old_data);

    SDL_FlushEvents(SDL_EVENT_FIRST, SDL_EVENT_LAST);
    assert(idris_sdl3_callbackFilterOpen(0, code));
    assert(!idris_sdl3_callbackFilterOpen(1, code));
    SDL_Event event = {0};
    event.type = code;
    assert(!SDL_PushEvent(&event));
    assert(idris_sdl3_countEvents(code, code) == 0);
    assert(idris_sdl3_callbackFilterClose());
    assert(SDL_PushEvent(&event));
    assert(idris_sdl3_callbackClose(watch));
    assert(idris_sdl3_callbackClose(other));
    SDL_FlushEvents(SDL_EVENT_FIRST, SDL_EVENT_LAST);
    SDL_QuitSubSystem(SDL_INIT_EVENTS);

    uint32_t format = idris_sdl3_audioFormat(2);
    void *stream = idris_sdl3_createAudioStream(format, 1, 8000, format, 1, 8000);
    assert(stream);
    void *get = idris_sdl3_callbackOpenAudio(stream, 0, 2);
    void *put = idris_sdl3_callbackOpenAudio(stream, 1, 2);
    assert(get && put && !idris_sdl3_callbackOpenAudio(stream, 1, 2));
    uint8_t bytes[8] = {0};
    assert(idris_sdl3_getAudioStreamData(stream, bytes, sizeof(bytes)) == 0);
    assert(idris_sdl3_putAudioStreamData(stream, bytes, sizeof(bytes)));
    assert(idris_sdl3_callbackPop(put));
    assert(idris_sdl3_getAudioStreamData(stream, bytes, sizeof(bytes)) == sizeof(bytes));
    notice = idris_sdl3_callbackPop(get);
    assert(notice);
    (void)idris_sdl3_callbackFirst(notice);
    (void)idris_sdl3_callbackSecond(notice);
    assert(idris_sdl3_callbackClose(put));
    assert(idris_sdl3_callbackClose(get));
    idris_sdl3_destroyAudioStream(stream);
}

static void event_checks(void)
{
    assert(idris_sdl3_initSubSystem(SDL_INIT_EVENTS));
    SDL_FlushEvents(SDL_EVENT_FIRST, SDL_EVENT_LAST);
    uint32_t type = idris_sdl3_registerUserEvent();
    assert(type >= SDL_EVENT_USER && type < SDL_EVENT_LAST);
    assert(idris_sdl3_pushUserEvent(type, 7, -42));
    assert(idris_sdl3_countEvents(type, type) == 1);
    void *peek = idris_sdl3_retrieveEvent(3, 0, type, type);
    assert(peek && idris_sdl3_eventSnapshotStatus(peek) == 1);
    assert(idris_sdl3_eventSnapshotType(peek) == type);
    assert(idris_sdl3_eventSnapshotInt(peek, 0) == 7);
    assert(idris_sdl3_eventSnapshotInt(peek, 1) == (uint64_t)(int64_t)-42);
    assert(!idris_sdl3_eventSnapshotInt(peek, 2));
    assert(!idris_sdl3_eventSnapshotInt(peek, 3));
    assert(idris_sdl3_countEvents(type, type) == 1);
    void *got = idris_sdl3_retrieveEvent(4, 0, type, type);
    assert(got && idris_sdl3_eventSnapshotStatus(got) == 1);
    assert(idris_sdl3_eventSnapshotType(got) == type);
    assert(idris_sdl3_countEvents(type, type) == 0);
    idris_sdl3_destroyEventSnapshot(got);
    idris_sdl3_destroyEventSnapshot(peek);

    SDL_Event event;
    SDL_zero(event);
    event.key.type = SDL_EVENT_KEY_DOWN;
    event.key.windowID = 7;
    event.key.which = 8;
    event.key.scancode = SDL_SCANCODE_A;
    event.key.key = SDLK_A;
    event.key.mod = SDL_KMOD_LSHIFT;
    event.key.raw = 19;
    event.key.down = true;
    event.key.repeat = true;
    assert(SDL_PushEvent(&event));
    got = idris_sdl3_retrieveEvent(4, 0, SDL_EVENT_KEY_DOWN, SDL_EVENT_KEY_DOWN);
    assert(got && idris_sdl3_eventSnapshotFamily(got) == 5);
    assert(idris_sdl3_eventSnapshotInt(got, 0) == 7);
    assert(idris_sdl3_eventSnapshotInt(got, 1) == 8);
    assert(idris_sdl3_eventSnapshotInt(got, 2) == SDL_SCANCODE_A);
    assert(idris_sdl3_eventSnapshotInt(got, 3) == SDLK_A);
    assert(idris_sdl3_eventSnapshotInt(got, 4) == SDL_KMOD_LSHIFT);
    assert(idris_sdl3_eventSnapshotInt(got, 5) == 19);
    assert(idris_sdl3_eventSnapshotInt(got, 6) && idris_sdl3_eventSnapshotInt(got, 7));
    idris_sdl3_destroyEventSnapshot(got);

    SDL_zero(event);
    event.motion.type = SDL_EVENT_MOUSE_MOTION;
    event.motion.x = 13.25f;
    event.motion.yrel = -3.5f;
    assert(SDL_PushEvent(&event));
    got = idris_sdl3_retrieveEvent(4, 0, SDL_EVENT_MOUSE_MOTION, SDL_EVENT_MOUSE_MOTION);
    assert(got && idris_sdl3_eventSnapshotFamily(got) == 9);
    assert(idris_sdl3_eventSnapshotFloat(got, 0) == 13.25);
    assert(idris_sdl3_eventSnapshotFloat(got, 3) == -3.5);
    idris_sdl3_destroyEventSnapshot(got);

    /* Static storage is valid for the whole synthetic event's lifetime. */
    SDL_zero(event);
    event.text.type = SDL_EVENT_TEXT_INPUT;
    event.text.text = "caf\xc3\xa9";
    assert(SDL_PeepEvents(&event, 1, SDL_ADDEVENT, SDL_EVENT_FIRST, SDL_EVENT_LAST) == 1);
    got = idris_sdl3_retrieveEvent(4, 0, SDL_EVENT_TEXT_INPUT, SDL_EVENT_TEXT_INPUT);
    assert(got && idris_sdl3_eventSnapshotFamily(got) == 6);
    assert(idris_sdl3_eventSnapshotText(got, 0) != event.text.text);
    SDL_FlushEvents(SDL_EVENT_FIRST, SDL_EVENT_LAST);
    SDL_PumpEvents();
    assert(strcmp(idris_sdl3_eventSnapshotText(got, 0), "caf\xc3\xa9") == 0);
    idris_sdl3_destroyEventSnapshot(got);
    idris_sdl3_quitSubSystem(SDL_INIT_EVENTS);
}

static void gpu_resource_checks(void *device, uint32_t rgba)
{
    uint8_t input[16] = {37, 91, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16};
    uint8_t output[16] = {0};
    void *a = idris_sdl3_createGPUBuffer(device, SDL_GPU_BUFFERUSAGE_VERTEX, 16);
    void *b = idris_sdl3_createGPUBuffer(device, SDL_GPU_BUFFERUSAGE_VERTEX, 16);
    void *up = idris_sdl3_createGPUTransferBuffer(device, SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD, 16);
    void *down = idris_sdl3_createGPUTransferBuffer(device, SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD, 16);
    assert(a && b && up && down);
    assert(idris_sdl3_writeGPUTransferBuffer(device, up, input, 0, 0, 16));
    assert(idris_sdl3_uploadGPUBuffer(device, up, 0, a, 0, 16));
    assert(idris_sdl3_copyGPUBuffer(device, a, 0, b, 0, 16));
    assert(idris_sdl3_downloadGPUBuffer(device, down, 0, b, 0, 16));
    assert(idris_sdl3_readGPUTransferBuffer(device, down, output, 0, 0, 16));
    assert(!memcmp(input, output, 16));

    void *t1 = idris_sdl3_createGPUTexture(device, SDL_GPU_TEXTURETYPE_2D, rgba,
        SDL_GPU_TEXTUREUSAGE_SAMPLER, 2, 2, 1, 1, SDL_GPU_SAMPLECOUNT_1);
    void *t2 = idris_sdl3_createGPUTexture(device, SDL_GPU_TEXTURETYPE_2D, rgba,
        SDL_GPU_TEXTUREUSAGE_SAMPLER, 2, 2, 1, 1, SDL_GPU_SAMPLECOUNT_1);
    assert(t1 && t2);
    assert(idris_sdl3_uploadGPUTexture(device, up, 0, t1, 0, 0, 0, 0, 0, 2, 2, 1));
    assert(idris_sdl3_copyGPUTexture(device, t1, 0, 0, t2, 0, 0, 2, 2, 1));
    assert(idris_sdl3_downloadGPUTexture(device, down, 0, t2, 0, 0, 0, 0, 0, 2, 2, 1));
    memset(output, 0, sizeof(output));
    assert(idris_sdl3_readGPUTransferBuffer(device, down, output, 0, 0, 16));
    assert(!memcmp(input, output, 16));

    void *sampler = idris_sdl3_createGPUSampler(device, SDL_GPU_FILTER_LINEAR, SDL_GPU_FILTER_LINEAR,
        SDL_GPU_SAMPLERMIPMAPMODE_LINEAR, SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
        SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE, SDL_GPU_SAMPLERADDRESSMODE_CLAMP_TO_EDGE,
        0, 1, 0, SDL_GPU_COMPAREOP_ALWAYS, 0, 0, 1000);
    assert(sampler);
    idris_sdl3_releaseGPUSampler(device, sampler);
    idris_sdl3_releaseGPUTexture(device, t2);
    idris_sdl3_releaseGPUTexture(device, t1);
    idris_sdl3_releaseGPUTransferBuffer(device, down);
    idris_sdl3_releaseGPUTransferBuffer(device, up);
    idris_sdl3_releaseGPUBuffer(device, b);
    idris_sdl3_releaseGPUBuffer(device, a);
}

static void gpu_command_checks(void *device, uint32_t rgba)
{
    void *target = idris_sdl3_createGPUTexture(device, SDL_GPU_TEXTURETYPE_2D, rgba,
        SDL_GPU_TEXTUREUSAGE_COLOR_TARGET, 2, 2, 1, 1, SDL_GPU_SAMPLECOUNT_1);
    assert(target);
    void *cmd = idris_sdl3_acquireGPUCommandBuffer(device);
    void *desc = idris_sdl3_newGPURenderInfo();
    assert(cmd && desc);
    assert(idris_sdl3_gpuRenderAddColor(desc, target, 1, 0, 1, 1, SDL_GPU_LOADOP_CLEAR,
        SDL_GPU_STOREOP_STORE, NULL));
    void *pass = idris_sdl3_beginGPURenderPass(cmd, desc);
    assert(pass);
    idris_sdl3_free(desc);
    idris_sdl3_endGPURenderPass(pass);
    void *fence = idris_sdl3_submitGPUCommandBufferFence(cmd);
    assert(fence && idris_sdl3_waitGPUFence(device, fence) && idris_sdl3_queryGPUFence(device, fence));
    idris_sdl3_releaseGPUFence(device, fence);
    cmd = idris_sdl3_acquireGPUCommandBuffer(device);
    desc = idris_sdl3_newGPURenderInfo();
    assert(cmd && desc);
    assert(idris_sdl3_gpuRenderAddColor(desc, target, 0, 1, 0, 1, SDL_GPU_LOADOP_CLEAR,
        SDL_GPU_STOREOP_STORE, NULL));
    pass = idris_sdl3_beginGPURenderPass(cmd, desc);
    assert(pass);
    idris_sdl3_free(desc);
    idris_sdl3_endGPURenderPass(pass);
    assert(idris_sdl3_cancelGPUCommandBuffer(cmd));
    void *down = idris_sdl3_createGPUTransferBuffer(device, SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD, 16);
    assert(down);
    assert(idris_sdl3_downloadGPUTexture(device, down, 0, target, 0, 0, 0, 0, 0, 2, 2, 1));
    uint8_t output[16] = {0};
    assert(idris_sdl3_readGPUTransferBuffer(device, down, output, 0, 0, 16));
    for (size_t i = 0; i < sizeof(output); i += 4)
        assert(output[i] == 255 && output[i+1] == 0 && output[i+2] == 255 && output[i+3] == 255);
    idris_sdl3_releaseGPUTransferBuffer(device, down);
    idris_sdl3_releaseGPUTexture(device, target);
}

static void gpu_pipeline_checks(void *device, uint32_t rgba)
{
    const char vertex_source[] =
        "#include <metal_stdlib>\nusing namespace metal;\n"
        "struct VertexInput { float2 position [[attribute(0)]]; };\n"
        "vertex float4 vertexMain(VertexInput input [[stage_in]]) { return float4(input.position, 0.0, 1.0); }\n";
    const char fragment_source[] =
        "#include <metal_stdlib>\nusing namespace metal;\n"
        "fragment float4 fragmentMain() { return float4(0.25, 0.5, 0.75, 1.0); }\n";
    if (!(idris_sdl3_gpuDeviceShaderFormats(device) & SDL_GPU_SHADERFORMAT_MSL)) {
        puts("SKIP: shader pipeline runtime fixture requires MSL support");
        return;
    }
    void *vertex = idris_sdl3_createGPUShader(device, (void *)vertex_source, sizeof(vertex_source)-1,
        "vertexMain", SDL_GPU_SHADERFORMAT_MSL, SDL_GPU_SHADERSTAGE_VERTEX, 0, 0, 0, 0);
    void *fragment = idris_sdl3_createGPUShader(device, (void *)fragment_source, sizeof(fragment_source)-1,
        "fragmentMain", SDL_GPU_SHADERFORMAT_MSL, SDL_GPU_SHADERSTAGE_FRAGMENT, 0, 0, 0, 0);
    if (!vertex || !fragment) fprintf(stderr, "Shader creation: %s\n", SDL_GetError());
    assert(vertex && fragment);
    void *info = idris_sdl3_newGPUPipelineInfo();
    assert(info);
    assert(idris_sdl3_gpuPipelineAddVertexBuffer(info, 0, 8, SDL_GPU_VERTEXINPUTRATE_VERTEX));
    assert(!idris_sdl3_gpuPipelineAddVertexBuffer(info, 0, 8, SDL_GPU_VERTEXINPUTRATE_VERTEX));
    assert(!idris_sdl3_gpuPipelineAddAttribute(info, 0, 1, SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, 0));
    assert(idris_sdl3_gpuPipelineAddAttribute(info, 0, 0, SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2, 0));
    assert(idris_sdl3_gpuPipelineAddColorTarget(info, rgba, SDL_GPU_BLENDFACTOR_SRC_ALPHA,
        SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA, SDL_GPU_BLENDOP_ADD, SDL_GPU_BLENDFACTOR_ONE,
        SDL_GPU_BLENDFACTOR_ONE_MINUS_SRC_ALPHA, SDL_GPU_BLENDOP_ADD, 1, 15, 1));
    assert(idris_sdl3_gpuPipelineRasterizer(info, SDL_GPU_PRIMITIVETYPE_TRIANGLELIST, SDL_GPU_FILLMODE_FILL,
        SDL_GPU_CULLMODE_NONE, SDL_GPU_FRONTFACE_COUNTER_CLOCKWISE, 0, 0, 0, 0, 1));
    idris_sdl3_gpuPipelineMultisample(info, SDL_GPU_SAMPLECOUNT_1, 0);
    assert(idris_sdl3_gpuPipelineDepthStencil(info, 0, 0, SDL_GPU_COMPAREOP_ALWAYS, 0, 0, 0, 255, 255));
    idris_sdl3_gpuPipelineStencilFace(info, 1, SDL_GPU_STENCILOP_KEEP, SDL_GPU_STENCILOP_KEEP,
        SDL_GPU_STENCILOP_KEEP, SDL_GPU_COMPAREOP_ALWAYS);
    idris_sdl3_gpuPipelineStencilFace(info, 0, SDL_GPU_STENCILOP_KEEP, SDL_GPU_STENCILOP_KEEP,
        SDL_GPU_STENCILOP_KEEP, SDL_GPU_COMPAREOP_ALWAYS);
    void *pipeline = idris_sdl3_createGPUGraphicsPipeline(device, vertex, fragment, info);
    if (!pipeline) fprintf(stderr, "Pipeline creation: %s\n", SDL_GetError());
    assert(pipeline);
    idris_sdl3_free(info);
    float vertices[6] = {-1, -1, 3, -1, -1, 3};
    void *vb = idris_sdl3_createGPUBuffer(device, SDL_GPU_BUFFERUSAGE_VERTEX, sizeof(vertices));
    void *up = idris_sdl3_createGPUTransferBuffer(device, SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD, sizeof(vertices));
    assert(vb && up);
    assert(idris_sdl3_writeGPUTransferBuffer(device, up, vertices, 0, 0, sizeof(vertices)));
    assert(idris_sdl3_uploadGPUBuffer(device, up, 0, vb, 0, sizeof(vertices)));
    void *target = idris_sdl3_createGPUTexture(device, SDL_GPU_TEXTURETYPE_2D, rgba,
        SDL_GPU_TEXTUREUSAGE_COLOR_TARGET, 4, 4, 1, 1, SDL_GPU_SAMPLECOUNT_1);
    void *cmd = idris_sdl3_acquireGPUCommandBuffer(device);
    void *desc = idris_sdl3_newGPURenderInfo();
    assert(target && cmd && desc);
    assert(idris_sdl3_gpuRenderAddColor(desc, target, 0, 0, 0, 1, SDL_GPU_LOADOP_CLEAR, SDL_GPU_STOREOP_STORE, NULL));
    void *pass = idris_sdl3_beginGPURenderPass(cmd, desc);
    assert(pass);
    idris_sdl3_free(desc);
    idris_sdl3_bindGPUGraphicsPipeline(pass, pipeline);
    idris_sdl3_bindGPUVertexBuffer(pass, 0, vb, 0);
    assert(idris_sdl3_setGPUViewport(pass, 0, 0, 4, 4, 0, 1));
    assert(idris_sdl3_setGPUScissor(pass, 0, 0, 4, 4));
    idris_sdl3_drawGPUPrimitives(pass, 3, 1, 0, 0);
    idris_sdl3_endGPURenderPass(pass);
    void *fence = idris_sdl3_submitGPUCommandBufferFence(cmd);
    assert(fence && idris_sdl3_waitGPUFence(device, fence));
    idris_sdl3_releaseGPUFence(device, fence);
    void *down = idris_sdl3_createGPUTransferBuffer(device, SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD, 64);
    assert(down && idris_sdl3_downloadGPUTexture(device, down, 0, target, 0, 0, 0, 0, 0, 4, 4, 1));
    uint8_t pixels[64] = {0};
    assert(idris_sdl3_readGPUTransferBuffer(device, down, pixels, 0, 0, 64));
    assert(pixels[0] >= 63 && pixels[0] <= 64 && pixels[1] >= 127 && pixels[1] <= 128 &&
        pixels[2] >= 191 && pixels[2] <= 192 && pixels[3] == 255);
    idris_sdl3_releaseGPUTransferBuffer(device, down);
    idris_sdl3_releaseGPUTexture(device, target);
    idris_sdl3_releaseGPUTransferBuffer(device, up);
    idris_sdl3_releaseGPUBuffer(device, vb);
    idris_sdl3_releaseGPUShader(device, fragment);
    idris_sdl3_releaseGPUShader(device, vertex);
    idris_sdl3_releaseGPUGraphicsPipeline(device, pipeline);
}

static void gpu_compute_checks(void *device)
{
    if (!(idris_sdl3_gpuDeviceShaderFormats(device) & SDL_GPU_SHADERFORMAT_MSL)) {
        puts("SKIP: compute fixture requires MSL support");
        return;
    }
    const char source[] =
        "#include <metal_stdlib>\nusing namespace metal;\n"
        "kernel void computeMain(constant uint& bias [[buffer(0)]], device const uint* input [[buffer(1)]], "
        "device uint* output [[buffer(2)]], uint i [[thread_position_in_grid]]) { output[i] = input[i] + bias; }";
    assert(!idris_sdl3_createGPUComputePipeline(device, (void *)source, sizeof(source)-1,
        "computeMain", SDL_GPU_SHADERFORMAT_MSL, 0, 0, 1, 0, 1, 1, 0, 1, 1));
    void *pipeline = idris_sdl3_createGPUComputePipeline(device, (void *)source, sizeof(source)-1,
        "computeMain", SDL_GPU_SHADERFORMAT_MSL, 0, 0, 1, 0, 1, 1, 1, 1, 1);
    if (!pipeline) fprintf(stderr, "Compute pipeline creation: %s\n", SDL_GetError());
    assert(pipeline);
    uint32_t input = 37, bias = 5, output = 0;
    uint32_t groups[3] = {1, 1, 1};
    void *in = idris_sdl3_createGPUBuffer(device, SDL_GPU_BUFFERUSAGE_COMPUTE_STORAGE_READ, 4);
    void *out = idris_sdl3_createGPUBuffer(device, SDL_GPU_BUFFERUSAGE_COMPUTE_STORAGE_WRITE, 4);
    void *indirect = idris_sdl3_createGPUBuffer(device, SDL_GPU_BUFFERUSAGE_INDIRECT, sizeof(groups));
    void *up = idris_sdl3_createGPUTransferBuffer(device, SDL_GPU_TRANSFERBUFFERUSAGE_UPLOAD, sizeof(groups));
    void *down = idris_sdl3_createGPUTransferBuffer(device, SDL_GPU_TRANSFERBUFFERUSAGE_DOWNLOAD, 4);
    assert(in && out && indirect && up && down);
    assert(idris_sdl3_writeGPUTransferBuffer(device, up, &input, 0, 0, 4));
    assert(idris_sdl3_uploadGPUBuffer(device, up, 0, in, 0, 4));
    assert(idris_sdl3_writeGPUTransferBuffer(device, up, groups, 0, 0, sizeof(groups)));
    assert(idris_sdl3_uploadGPUBuffer(device, up, 0, indirect, 0, sizeof(groups)));

    void *cmd = idris_sdl3_acquireGPUCommandBuffer(device);
    assert(cmd);
    for (int i = 0; i < 2; ++i) {
        void *desc = idris_sdl3_newGPUComputeInfo();
        assert(desc && idris_sdl3_gpuComputeAddBuffer(desc, out, 0));
        void *pass = idris_sdl3_beginGPUComputePass(cmd, desc);
        assert(pass);
        idris_sdl3_free(desc);
        idris_sdl3_bindGPUComputePipeline(pass, pipeline);
        idris_sdl3_bindGPUComputeStorageBuffer(pass, 0, in);
        bias = 5 + i;
        idris_sdl3_pushGPUComputeUniformData(cmd, 0, &bias, 0, 4);
        if (i == 0) idris_sdl3_dispatchGPUCompute(pass, 1, 1, 1);
        else idris_sdl3_dispatchGPUComputeIndirect(pass, indirect, 0);
        idris_sdl3_endGPUComputePass(pass);
    }
    void *fence = idris_sdl3_submitGPUCommandBufferFence(cmd);
    assert(fence && idris_sdl3_waitGPUFence(device, fence));
    idris_sdl3_releaseGPUFence(device, fence);
    assert(idris_sdl3_downloadGPUBuffer(device, down, 0, out, 0, 4));
    assert(idris_sdl3_readGPUTransferBuffer(device, down, &output, 0, 0, 4));
    assert(output == 43);
    idris_sdl3_releaseGPUTransferBuffer(device, down);
    idris_sdl3_releaseGPUTransferBuffer(device, up);
    idris_sdl3_releaseGPUBuffer(device, indirect);
    idris_sdl3_releaseGPUBuffer(device, out);
    idris_sdl3_releaseGPUBuffer(device, in);
    idris_sdl3_releaseGPUComputePipeline(device, pipeline);
}

static void gpu_checks(void)
{
    uint32_t rgba = idris_sdl3_gpuTextureFormat(3);
    uint32_t bgra = idris_sdl3_gpuTextureFormat(11);
    uint32_t bc1 = idris_sdl3_gpuTextureFormat(12);
    assert(rgba == SDL_GPU_TEXTUREFORMAT_R8G8B8A8_UNORM);
    assert(bgra == SDL_GPU_TEXTUREFORMAT_B8G8R8A8_UNORM && rgba != bgra);
    assert(idris_sdl3_gpuTextureTexelBlockSize(rgba) == 4);
    assert(idris_sdl3_gpuTextureTexelBlockSize(bc1) == 8);
    assert(idris_sdl3_gpuColorTexelBytes(rgba) == 4);
    assert(idris_sdl3_gpuColorTexelBytes(bc1) == 0);
    uint32_t pixel = idris_sdl3_pixelFormatFromGPUTextureFormat(rgba);
    assert(pixel && idris_sdl3_gpuTextureFormatFromPixelFormat(pixel) == rgba);
    assert(idris_sdl3_gpuShaderFormat(1) == SDL_GPU_SHADERFORMAT_SPIRV);
    assert(idris_sdl3_gpuShaderFormat(4) == SDL_GPU_SHADERFORMAT_MSL);
    assert(idris_sdl3_gpuPresentMode(0) == SDL_GPU_PRESENTMODE_VSYNC);
    assert(idris_sdl3_gpuSwapchainComposition(0) == SDL_GPU_SWAPCHAINCOMPOSITION_SDR);
    assert(idris_sdl3_gpuSampleCount(2) == SDL_GPU_SAMPLECOUNT_4);
    assert(idris_sdl3_gpuTextureType(0) == SDL_GPU_TEXTURETYPE_2D);
    assert(idris_sdl3_gpuTextureUsage(0) == SDL_GPU_TEXTUREUSAGE_SAMPLER);
    assert(idris_sdl3_gpuShaderStage(0) == SDL_GPU_SHADERSTAGE_VERTEX);
    assert(idris_sdl3_gpuShaderStage(1) == SDL_GPU_SHADERSTAGE_FRAGMENT);
    assert(idris_sdl3_gpuVertexElementFormat(9) == SDL_GPU_VERTEXELEMENTFORMAT_FLOAT2);
    assert(idris_sdl3_gpuPrimitiveType(0) == SDL_GPU_PRIMITIVETYPE_TRIANGLELIST);
    assert(idris_sdl3_gpuStencilFormat(SDL_GPU_TEXTUREFORMAT_D24_UNORM_S8_UINT));
    assert(!idris_sdl3_gpuStencilFormat(rgba));
    int64_t drivers = idris_sdl3_gpuDriverCount();
    assert(drivers >= 0);
    for (uint32_t i = 0; i < (uint32_t)drivers; ++i) {
        char *name = idris_sdl3_gpuDriverName(i);
        assert(name && *name);
        idris_sdl3_free(name);
    }
    assert(!idris_sdl3_gpuDriverName((uint32_t)drivers));
    assert(!idris_sdl3_gpuCreateConfigProperties(0, 1, "", 0, 0, 0, 1, 1, 1, 1));

    const char *required = SDL_getenv("SDL3_TEST_GPU");
    bool strict = required && strcmp(required, "1") == 0;
    assert(idris_sdl3_initSubSystem(SDL_INIT_VIDEO));
    const char *video = SDL_GetCurrentVideoDriver();
    if (video && (!strcmp(video, "dummy") || !strcmp(video, "offscreen"))) {
        if (strict) { fprintf(stderr, "GPU tests require a desktop video backend\n"); assert(!strict); }
        puts("SKIP: GPU runtime checks: headless video backend");
        idris_sdl3_quitSubSystem(SDL_INIT_VIDEO);
        return;
    }
    uint32_t mask = SDL_GPU_SHADERFORMAT_SPIRV | SDL_GPU_SHADERFORMAT_DXBC |
        SDL_GPU_SHADERFORMAT_DXIL | SDL_GPU_SHADERFORMAT_MSL | SDL_GPU_SHADERFORMAT_METALLIB;
    uint32_t props = idris_sdl3_gpuCreateConfigProperties(mask, 1, "", 0, 0, 0, 1, 1, 1, 1);
    assert(props);
    bool supported = idris_sdl3_gpuSupportsProperties(props);
    if (!supported) {
        if (strict) { fprintf(stderr, "GPU tests require a compatible GPU: %s\n", SDL_GetError()); assert(!strict); }
        puts("SKIP: GPU runtime checks: no compatible GPU configuration");
        idris_sdl3_destroyProperties(props);
        idris_sdl3_quitSubSystem(SDL_INIT_VIDEO);
        return;
    }
    void *device = idris_sdl3_createGPUDeviceWithProperties(props);
    idris_sdl3_destroyProperties(props);
    assert(device);
    char *backend = idris_sdl3_gpuDeviceDriver(device);
    assert(backend && *backend);
    idris_sdl3_free(backend);
    assert(idris_sdl3_gpuDeviceShaderFormats(device) != 0);
    assert(idris_sdl3_gpuDeviceProperties(device));
    assert(idris_sdl3_gpuTextureSupportsFormat(device, rgba, SDL_GPU_TEXTURETYPE_2D, SDL_GPU_TEXTUREUSAGE_SAMPLER));
    assert(!idris_sdl3_setGPUAllowedFramesInFlight(device, 0));
    assert(!idris_sdl3_setGPUAllowedFramesInFlight(device, 4));
    assert(idris_sdl3_setGPUAllowedFramesInFlight(device, 2));
    gpu_resource_checks(device, rgba);
    gpu_pipeline_checks(device, rgba);
    gpu_command_checks(device, rgba);
    gpu_compute_checks(device);

    void *window = idris_sdl3_createWindow("Idris2 GPU checks", 160, 120, SDL_WINDOW_HIDDEN);
    assert(window);
    assert(idris_sdl3_claimGPUWindow(device, window));
    assert(!idris_sdl3_claimGPUWindow(device, window));
    assert(!idris_sdl3_createRenderer(window, 0, "software"));
    assert(idris_sdl3_gpuWindowSupportsPresentMode(device, window, SDL_GPU_PRESENTMODE_VSYNC));
    assert(idris_sdl3_gpuWindowSupportsComposition(device, window, SDL_GPU_SWAPCHAINCOMPOSITION_SDR));
    assert(idris_sdl3_gpuSwapchainTextureFormat(device, window));
    assert(idris_sdl3_setGPUSwapchainParameters(device, window, SDL_GPU_SWAPCHAINCOMPOSITION_SDR, SDL_GPU_PRESENTMODE_VSYNC));
    if (idris_sdl3_gpuWindowSupportsPresentMode(device, window, SDL_GPU_PRESENTMODE_IMMEDIATE)) {
        assert(idris_sdl3_setGPUSwapchainParameters(device, window, SDL_GPU_SWAPCHAINCOMPOSITION_SDR, SDL_GPU_PRESENTMODE_IMMEDIATE));
        assert(idris_sdl3_setGPUSwapchainParameters(device, window, SDL_GPU_SWAPCHAINCOMPOSITION_SDR, SDL_GPU_PRESENTMODE_VSYNC));
    }
    assert(idris_sdl3_waitForGPUSwapchain(device, window));
    idris_sdl3_releaseGPUWindow(device, window);
    assert(idris_sdl3_claimGPUWindow(device, window));
    idris_sdl3_releaseGPUWindow(device, window);
    idris_sdl3_destroyWindow(window);

    window = idris_sdl3_createWindow("Idris2 frame checks", 160, 120, SDL_WINDOW_RESIZABLE);
    assert(window && idris_sdl3_claimGPUWindow(device, window));
    SDL_PumpEvents();
    void *frame_cmd = idris_sdl3_acquireGPUCommandBuffer(device);
    assert(frame_cmd);
    void *frame = idris_sdl3_acquireGPUFrame(frame_cmd, window, 0);
    assert(frame);
    void *drawable = idris_sdl3_gpuFrameTexture(frame);
    if (drawable) {
        assert(idris_sdl3_gpuFrameWidth(frame) && idris_sdl3_gpuFrameHeight(frame));
        void *desc = idris_sdl3_newGPURenderInfo();
        assert(desc && idris_sdl3_gpuRenderAddColor(desc, drawable, 0, 0, 0, 1,
            SDL_GPU_LOADOP_CLEAR, SDL_GPU_STOREOP_STORE, NULL));
        void *pass = idris_sdl3_beginGPURenderPass(frame_cmd, desc);
        assert(pass);
        idris_sdl3_free(desc);
        idris_sdl3_endGPURenderPass(pass);
        void *fence = idris_sdl3_submitGPUCommandBufferFence(frame_cmd);
        assert(fence && idris_sdl3_waitGPUFence(device, fence));
        idris_sdl3_releaseGPUFence(device, fence);
    } else {
        puts("SKIP: GPU window did not supply a drawable");
        assert(idris_sdl3_cancelGPUCommandBuffer(frame_cmd));
    }
    idris_sdl3_free(frame);

    idris_sdl3_releaseGPUWindow(device, window);
    idris_sdl3_destroyWindow(window);

    window = idris_sdl3_createWindow("Idris2 renderer exclusion", 160, 120, SDL_WINDOW_HIDDEN);
    assert(window);
    void *renderer = idris_sdl3_createRenderer(window, 0, "software");
    assert(renderer && !idris_sdl3_claimGPUWindow(device, window));
    idris_sdl3_destroyRenderer(renderer);
    idris_sdl3_destroyWindow(window);
    assert(idris_sdl3_waitForGPUIdle(device));
    idris_sdl3_destroyGPUDevice(device);
    idris_sdl3_quitSubSystem(SDL_INIT_VIDEO);
}

static void audio_checks(void)
{
    uint32_t u8 = idris_sdl3_audioFormat(0);
    uint32_t s16 = idris_sdl3_audioFormat(2);
    assert(idris_sdl3_audioFormatBytes(u8) == 1);
    assert(idris_sdl3_audioFormatBytes(s16) == 2);
    assert(!idris_sdl3_createAudioStream(u8, 0, 8000, s16, 1, 8000));
    void *stream = idris_sdl3_createAudioStream(u8, 1, 8000, s16, 1, 8000);
    assert(stream);
    void *formats = idris_sdl3_audioStreamFormats(stream);
    assert(formats && idris_sdl3_snapshotInt(formats, 0) == u8);
    assert(idris_sdl3_snapshotInt(formats, 3) == s16);
    idris_sdl3_free(formats);
    uint8_t src[] = {128, 128, 128, 128};
    uint8_t dst[8] = {0};
    assert(idris_sdl3_getAudioStreamData(stream, dst, sizeof(dst)) == 0);
    assert(idris_sdl3_putAudioStreamData(stream, src, sizeof(src)));
    assert(idris_sdl3_audioStreamQueued(stream) == sizeof(src));
    assert(idris_sdl3_flushAudioStream(stream));
    assert(idris_sdl3_audioStreamAvailable(stream) == sizeof(dst));
    assert(idris_sdl3_getAudioStreamData(stream, dst, sizeof(dst)) == sizeof(dst));
    for (size_t i = 0; i < sizeof(dst); ++i) assert(dst[i] == 0);
    assert(idris_sdl3_audioStreamAvailable(stream) == 0);
    assert(idris_sdl3_setAudioStreamFormats(stream, s16, 1, 8000, s16, 1, 8000));
    assert(!idris_sdl3_putAudioStreamData(stream, src, 1));
    assert(idris_sdl3_putAudioStreamData(stream, src, sizeof(src)));
    assert(idris_sdl3_clearAudioStream(stream));
    assert(idris_sdl3_audioStreamQueued(stream) == 0);
    assert(idris_sdl3_setAudioStreamGain(stream, 0.5));
    assert(idris_sdl3_audioStreamGain(stream) == 0.5);
    assert(!idris_sdl3_setAudioStreamGain(stream, -1));
    assert(idris_sdl3_setAudioStreamFrequencyRatio(stream, 2));
    assert(idris_sdl3_audioStreamFrequencyRatio(stream) == 2);
    assert(!idris_sdl3_setAudioStreamFrequencyRatio(stream, 0));
    idris_sdl3_destroyAudioStream(stream);

    void *wav = idris_sdl3_loadWAV("../test/fixtures/phase4.wav");
    if (!wav) wav = idris_sdl3_loadWAV("test/fixtures/phase4.wav");
    assert(wav);
    void *info = idris_sdl3_wavInfo(wav);
    assert(info && idris_sdl3_snapshotInt(info, 0) == u8);
    assert(idris_sdl3_snapshotInt(info, 2) == 8000);
    assert(idris_sdl3_snapshotInt(info, 3) == 4);
    idris_sdl3_free(info);
    assert(!idris_sdl3_copyWAV(wav, dst, 3));
    assert(idris_sdl3_copyWAV(wav, dst, sizeof(dst)));
    assert(dst[0] == 0 && dst[1] == 128 && dst[2] == 255 && dst[3] == 64);
    stream = idris_sdl3_createAudioStream(u8, 1, 16000, u8, 1, 8000);
    assert(stream && !idris_sdl3_putWAV(stream, wav));
    idris_sdl3_destroyAudioStream(stream);
    stream = idris_sdl3_createAudioStream(u8, 1, 8000, u8, 1, 8000);
    assert(stream && idris_sdl3_putWAV(stream, wav));
    idris_sdl3_destroyWAV(wav);
    assert(idris_sdl3_getAudioStreamData(stream, dst, 4) == 4);
    assert(dst[0] == 0 && dst[1] == 128 && dst[2] == 255 && dst[3] == 64);
    idris_sdl3_destroyAudioStream(stream);

    assert(SDL_SetHintWithPriority(SDL_HINT_AUDIO_DRIVER, "dummy", SDL_HINT_OVERRIDE));
    assert(idris_sdl3_initSubSystem(SDL_INIT_AUDIO));
    char *driver = idris_sdl3_currentAudioDriver();
    assert(driver && strcmp(driver, "dummy") == 0);
    idris_sdl3_free(driver);
    void *ids = idris_sdl3_audioDeviceList(0);
    assert(ids); idris_sdl3_free(ids);
    ids = idris_sdl3_audioDeviceList(1);
    assert(ids); idris_sdl3_free(ids);
    uint32_t playback = idris_sdl3_defaultAudioDevice(0);
    uint32_t device = idris_sdl3_openAudioDevice(playback);
    assert(device);
    assert(idris_sdl3_pauseAudioDevice(device));
    assert(idris_sdl3_audioDevicePaused(device) == 1);
    assert(idris_sdl3_setAudioDeviceGain(device, 0.5));
    assert(idris_sdl3_audioDeviceGain(device) == 0.5);
    info = idris_sdl3_audioDeviceFormat(device);
    assert(info && idris_sdl3_snapshotInt(info, 2) > 0);
    idris_sdl3_free(info);
    stream = idris_sdl3_createAudioStream(s16, 1, 8000, s16, 1, 8000);
    assert(stream && idris_sdl3_bindAudioStream(device, stream));
    assert(idris_sdl3_audioStreamDevice(stream) == device);
    idris_sdl3_destroyAudioStream(stream);
    idris_sdl3_closeAudioDevice(device);

    stream = idris_sdl3_openAudioDeviceStream(playback, s16, 1, 8000);
    assert(stream);
    device = idris_sdl3_audioStreamDevice(stream);
    assert(device && idris_sdl3_audioDevicePaused(device) == 1);
    assert(idris_sdl3_putAudioStreamData(stream, src, sizeof(src)));
    assert(idris_sdl3_resumeAudioDevice(device));
    assert(idris_sdl3_audioDevicePaused(device) == 0);
    assert(idris_sdl3_pauseAudioDevice(device));
    idris_sdl3_destroyAudioStream(stream);

    stream = idris_sdl3_openAudioDeviceStream(idris_sdl3_defaultAudioDevice(1), s16, 1, 8000);
    assert(stream);
    formats = idris_sdl3_audioStreamFormats(stream);
    assert(formats && idris_sdl3_snapshotInt(formats, 3) == s16);
    idris_sdl3_free(formats);
    assert(idris_sdl3_getAudioStreamData(stream, dst, sizeof(dst)) == 0);
    idris_sdl3_destroyAudioStream(stream);
    idris_sdl3_quitSubSystem(SDL_INIT_AUDIO);
    SDL_ResetHint(SDL_HINT_AUDIO_DRIVER);
}

static void device_checks(void)
{
    assert(SDL_SetHint(SDL_HINT_JOYSTICK_ALLOW_BACKGROUND_EVENTS, "1"));
    assert(idris_sdl3_initSubSystem(SDL_INIT_GAMEPAD));
    uint32_t id = idris_sdl3_attachVirtualJoystick("Idris2 raw", 0, 2, 3, 1, 1, 0x1234, 0x5678);
    assert(id && idris_sdl3_isJoystickVirtual(id));
    void *ids = idris_sdl3_joystickDeviceList();
    assert(ids);
    bool found = false;
    for (uint32_t i = 0; i < idris_sdl3_joystickDeviceCount(ids); ++i)
        if (idris_sdl3_joystickDeviceAt(ids, i) == id) found = true;
    assert(found);
    idris_sdl3_free(ids);
    void *joystick = idris_sdl3_openJoystick(id);
    assert(joystick && idris_sdl3_joystickConnected(joystick));
    assert(idris_sdl3_joystickID(joystick) == id);
    assert(idris_sdl3_joystickVendor(joystick) == 0x1234);
    assert(idris_sdl3_joystickProduct(joystick) == 0x5678);
    assert(idris_sdl3_joystickNumAxes(joystick) == 2);
    assert(idris_sdl3_joystickNumButtons(joystick) == 3);
    assert(idris_sdl3_joystickNumHats(joystick) == 1);
    int64_t balls = idris_sdl3_joystickNumBalls(joystick);
    assert(balls == 0 || balls == 1);
    assert(!idris_sdl3_virtualJoystickBall(joystick, 1, 0, 0));
    assert(!idris_sdl3_joystickBall(joystick, 1));
    assert(idris_sdl3_joystickAxis(joystick, 2) == 65536);
    assert(idris_sdl3_joystickButton(joystick, 3) == -1);
    assert(!idris_sdl3_virtualJoystickAxis(joystick, 2, 0));
    assert(idris_sdl3_virtualJoystickAxis(joystick, 1, -12345));
    assert(idris_sdl3_virtualJoystickButton(joystick, 2, 1));
    assert(idris_sdl3_virtualJoystickHat(joystick, 0, SDL_HAT_RIGHTUP));
    if (balls == 1) {
        assert(idris_sdl3_virtualJoystickBall(joystick, 0, -6, 9));
    } else {
        puts("SKIP: SDL virtual joystick did not expose the requested trackball");
        assert(!idris_sdl3_virtualJoystickBall(joystick, 0, -6, 9));
        assert(!idris_sdl3_joystickBall(joystick, 0));
    }
    idris_sdl3_updateJoysticks();
    assert(idris_sdl3_joystickAxis(joystick, 1) == -12345);
    assert(idris_sdl3_joystickButton(joystick, 2) == 1);
    assert(idris_sdl3_joystickHat(joystick, 0) == SDL_HAT_RIGHTUP);
    if (balls == 1) {
        void *ball = idris_sdl3_joystickBall(joystick, 0);
        assert(ball && idris_sdl3_snapshotInt(ball, 0) == -6 && idris_sdl3_snapshotInt(ball, 1) == 9);
        idris_sdl3_free(ball);
        ball = idris_sdl3_joystickBall(joystick, 0);
        assert(ball && idris_sdl3_snapshotInt(ball, 0) == 0 && idris_sdl3_snapshotInt(ball, 1) == 0);
        idris_sdl3_free(ball);
    }
    idris_sdl3_closeJoystick(joystick);
    assert(idris_sdl3_detachVirtualJoystick(id));
    assert(!idris_sdl3_isJoystickVirtual(id));

    id = idris_sdl3_attachVirtualJoystick("Idris2 pad", 2, 0, 0, 0, 0, 0, 0);
    assert(id && idris_sdl3_isGamepad(id));
    joystick = idris_sdl3_openJoystick(id);
    void *pad = idris_sdl3_openGamepad(id);
    assert(joystick && pad && idris_sdl3_gamepadID(pad) == id);
    assert(idris_sdl3_gamepadHasAxis(pad, SDL_GAMEPAD_AXIS_LEFTX));
    assert(idris_sdl3_gamepadHasButton(pad, SDL_GAMEPAD_BUTTON_SOUTH));
    assert(idris_sdl3_virtualJoystickAxis(joystick, SDL_GAMEPAD_AXIS_LEFTX, 23456));
    assert(idris_sdl3_virtualJoystickButton(joystick, SDL_GAMEPAD_BUTTON_SOUTH, 1));
    idris_sdl3_updateGamepads();
    assert(idris_sdl3_gamepadAxis(pad, SDL_GAMEPAD_AXIS_LEFTX) == 23456);
    assert(idris_sdl3_gamepadButton(pad, SDL_GAMEPAD_BUTTON_SOUTH) == 1);
    assert(idris_sdl3_gamepadNumTouchpads(pad) == 1);
    assert(idris_sdl3_gamepadNumTouchpadFingers(pad, 0) == 2);
    assert(idris_sdl3_virtualJoystickTouchpad(joystick, 0, 0, 1, 0.25, 0.5, 0.75));
    idris_sdl3_updateGamepads();
    void *finger = idris_sdl3_gamepadTouchpadFinger(pad, 0, 0);
    assert(finger && idris_sdl3_snapshotDouble(finger, 0) == 1.0);
    assert(idris_sdl3_snapshotDouble(finger, 1) == 0.25 && idris_sdl3_snapshotDouble(finger, 2) == 0.5);
    assert(idris_sdl3_snapshotDouble(finger, 3) == 0.75);
    idris_sdl3_free(finger);
    assert(idris_sdl3_gamepadHasSensor(pad, SDL_SENSOR_ACCEL));
    assert(idris_sdl3_gamepadSetSensorEnabled(pad, SDL_SENSOR_ACCEL, 1));
    assert(idris_sdl3_virtualJoystickSensor(joystick, SDL_SENSOR_ACCEL, SDL_GetTicksNS(), 1.25, -2.5, 3.75));
    idris_sdl3_updateGamepads();
    void *sample = idris_sdl3_gamepadSensorSample(pad, SDL_SENSOR_ACCEL, 3);
    assert(sample && idris_sdl3_snapshotDouble(sample, 0) == 1.25);
    assert(idris_sdl3_snapshotDouble(sample, 1) == -2.5 && idris_sdl3_snapshotDouble(sample, 2) == 3.75);
    idris_sdl3_free(sample);
    assert(!idris_sdl3_gamepadSensorSample(pad, SDL_SENSOR_ACCEL, 0));
    assert(idris_sdl3_gamepadSetSensorEnabled(pad, SDL_SENSOR_ACCEL, 0));
    idris_sdl3_closeGamepad(pad);
    idris_sdl3_closeJoystick(joystick);
    assert(idris_sdl3_detachVirtualJoystick(id));
    idris_sdl3_quitSubSystem(SDL_INIT_GAMEPAD);
}

typedef struct ThreadConditionFixture {
    void *mutex;
    void *condition;
    bool ready;
} ThreadConditionFixture;

static int SDLCALL thread_condition_worker(void *userdata)
{
    ThreadConditionFixture *fixture = userdata;
    /* A different OS thread has an independent binding-owned TLS value. */
    assert(!idris_sdl3_tlsGetCell());
    assert(idris_sdl3_tlsSetValue(99));
    assert(idris_sdl3_tlsCellValue(idris_sdl3_tlsGetCell()) == 99);
    idris_sdl3_lockMutex(fixture->mutex);
    fixture->ready = true;
    idris_sdl3_signalCondition(fixture->condition);
    idris_sdl3_unlockMutex(fixture->mutex);
    return -17;
}

static void threading_checks(void)
{
    assert(idris_sdl3_currentThreadID());
    assert(!idris_sdl3_threadStartStatus("", 0, 0));
    assert(!idris_sdl3_threadStartStatus("bad", 60001, 0));
    void *thread = idris_sdl3_threadStartStatus("status", 0, -42);
    if (!thread) fprintf(stderr, "Unable to create status worker: %s\n", SDL_GetError());
    assert(thread);
    char *name = idris_sdl3_threadName(thread);
    assert(name && strcmp(name, "status") == 0);
    idris_sdl3_free(name);
    assert(idris_sdl3_threadJoin(thread) == -42);
    assert(idris_sdl3_threadJoin(thread) == -42);
    assert(idris_sdl3_threadState(thread) == 4);
    assert(!idris_sdl3_threadID(thread));
    idris_sdl3_threadDestroy(thread);

    void *mutex = idris_sdl3_createMutex();
    void *condition = idris_sdl3_createCondition();
    assert(mutex && condition);
    ThreadConditionFixture fixture = { mutex, condition, false };
    IdrisSDLNativeTask task = { thread_condition_worker, &fixture };
    assert(idris_sdl3_tlsSetValue(UINT64_MAX));
    idris_sdl3_lockMutex(mutex);
    thread = idris_sdl3_threadStartJob("condition", 4, &task, 0, 0);
    assert(thread);
    /* Test the predicate rather than assuming a wakeup is a notification.
     * Release the mutex before joining even when the wait times out. */
    for (unsigned attempts = 0; !fixture.ready && attempts < 10; ++attempts)
        idris_sdl3_waitConditionTimeout(condition, mutex, 500);
    bool ready = fixture.ready;
    idris_sdl3_unlockMutex(mutex);
    assert(idris_sdl3_threadJoin(thread) == -17);
    assert(ready);
    idris_sdl3_threadDestroy(thread);
    assert(idris_sdl3_tlsCellValue(idris_sdl3_tlsGetCell()) == UINT64_MAX);
    idris_sdl3_tlsClearValue();
    assert(!idris_sdl3_tlsGetCell());
    idris_sdl3_destroyCondition(condition);
    idris_sdl3_destroyMutex(mutex);

    void *rw = idris_sdl3_createRWLock();
    assert(rw && idris_sdl3_tryLockRead(rw));
    idris_sdl3_unlockRWLock(rw);
    assert(idris_sdl3_tryLockWrite(rw));
    idris_sdl3_unlockRWLock(rw);
    idris_sdl3_destroyRWLock(rw);

    void *sem = idris_sdl3_createSemaphore(0);
    assert(sem && !idris_sdl3_tryWaitSemaphore(sem));
    assert(!idris_sdl3_waitSemaphoreTimeout(sem, 0));
    thread = idris_sdl3_threadStartJob("signal", 2, sem, 1, 0);
    assert(thread && idris_sdl3_waitSemaphoreTimeout(sem, 5000));
    idris_sdl3_threadDestroy(thread);
    /* Keep the worker waiting while its native thread ID becomes available.
     * Successful creation does not guarantee that the worker has run yet. */
    thread = idris_sdl3_threadStartJob("identity", 3, sem, 10000, 0);
    if (!thread) fprintf(stderr, "Unable to create identity worker: %s\n", SDL_GetError());
    assert(thread);
    uint64_t worker_id = 0;
    for (unsigned attempt = 0; attempt < 1000; ++attempt) {
        worker_id = idris_sdl3_threadID(thread);
        if (worker_id) break;
        idris_sdl3_delay(1);
    }
    assert(worker_id && worker_id != idris_sdl3_currentThreadID());
    idris_sdl3_signalSemaphore(sem);
    assert(idris_sdl3_threadJoin(thread) == 0);
    assert(!idris_sdl3_threadID(thread));
    idris_sdl3_threadDestroy(thread);

    thread = idris_sdl3_threadStartJob("wait", 3, sem, 0, 0);
    assert(thread && idris_sdl3_threadJoin(thread) == 1);
    idris_sdl3_threadDestroy(thread);
    assert(idris_sdl3_semaphoreValue(sem) == 0);
    idris_sdl3_destroySemaphore(sem);

    void *atomic = idris_sdl3_createAtomicInt(INT32_MAX);
    assert(atomic && idris_sdl3_addAtomicInt(atomic, 1) == INT32_MAX);
    assert(idris_sdl3_getAtomicInt(atomic) == INT32_MIN);
    assert(idris_sdl3_setAtomicInt(atomic, 0) == INT32_MIN);
    void *a = idris_sdl3_threadStartJob("add-a", 1, atomic, 20000, 1);
    void *b = idris_sdl3_threadStartJob("add-b", 1, atomic, 20000, 1);
    assert(a && b);
    idris_sdl3_addAtomicInt(atomic, 2);
    idris_sdl3_threadDestroy(a);
    idris_sdl3_threadDestroy(b);
    assert(idris_sdl3_getAtomicInt(atomic) == 40002);
    idris_sdl3_free(atomic);
    atomic = idris_sdl3_createAtomicU32(UINT32_MAX);
    assert(atomic && idris_sdl3_addAtomicU32(atomic, 2) == UINT32_MAX);
    assert(idris_sdl3_getAtomicU32(atomic) == 1);
    assert(idris_sdl3_casAtomicU32(atomic, 1, 5));
    assert(!idris_sdl3_casAtomicU32(atomic, 1, 6));
    idris_sdl3_free(atomic);

    int first = 1, second = 2;
    atomic = idris_sdl3_createAtomicPointer(&first);
    assert(atomic && idris_sdl3_getAtomicPointer(atomic) == &first);
    assert(!idris_sdl3_casAtomicPointer(atomic, NULL, &second));
    assert(idris_sdl3_casAtomicPointer(atomic, &first, &second));
    assert(idris_sdl3_setAtomicPointer(atomic, NULL) == &second);
    assert(!idris_sdl3_getAtomicPointer(atomic));
    idris_sdl3_free(atomic);

    void *spin = idris_sdl3_createSpinLock();
    assert(spin && idris_sdl3_tryLockSpinLock(spin));
    assert(!idris_sdl3_tryLockSpinLock(spin));
    idris_sdl3_unlockSpinLock(spin);
    idris_sdl3_free(spin);
    idris_sdl3_memoryBarrierAcquire();
    idris_sdl3_memoryBarrierRelease();
}

static void *await_async(void *queue)
{
    for (unsigned attempt = 0; attempt < 100; ++attempt) {
        void *task = idris_sdl3_asyncTake(queue, 100);
        if (task) return task;
        assert(!idris_sdl3_asyncTakeFailed(queue));
    }
    assert(!"Timed out waiting for async result");
    return NULL;
}

static void async_checks(void)
{
    SDL_Time now;
    assert(SDL_GetCurrentTime(&now));
    char root[128], path[160];
    snprintf(root, sizeof(root), "sdl3-async-native-%lld-%llu",
             (long long)now, (unsigned long long)SDL_GetPerformanceCounter());
    assert(!idris_sdl3_fsPathExists(root));
    assert(idris_sdl3_fsCreateDirectory(root));
    snprintf(path, sizeof(path), "%s/file.bin", root);
    assert(!idris_sdl3_asyncQueueCreate(0, 4, 1));
    void *q = idris_sdl3_asyncQueueCreate(3, 4, 1);
    assert(q && !idris_sdl3_asyncTake(q, 0) && !idris_sdl3_asyncTakeFailed(q));
    uint64_t f = idris_sdl3_asyncFileOpen(q, path, 1);
    assert(f && idris_sdl3_asyncFileSize(q, f) == 0);
    assert(!idris_sdl3_asyncFileOpen(q, path, 0));
    uint8_t a[2] = { 0x12, 0x34 }, b[2] = { 0x56, 0x78 };
    uint64_t first = idris_sdl3_asyncSubmitWrite(q, f, 0, a, 2, 0, 2);
    uint64_t second = idris_sdl3_asyncSubmitWrite(q, f, 2, b, 2, 0, 2);
    assert(first && second && first != second);
    a[0] = b[0] = 0xff;
    assert(!idris_sdl3_asyncSubmitWrite(q, f, 4, a, 2, 0, 1));
    uint64_t close = idris_sdl3_asyncSubmitClose(q, f, 1);
    assert(close && close != first && close != second);
    assert(!idris_sdl3_asyncSubmitClose(q, f, 0));
    assert(idris_sdl3_asyncFileSize(q, f) == -1);
    assert(idris_sdl3_asyncQueueCount(q) == 3 && idris_sdl3_asyncQueueBytes(q) == 4);
    unsigned seen = 0;
    for (unsigned i = 0; i < 3; ++i) {
        void *task = await_async(q);
        uint64_t id = idris_sdl3_asyncOutcomeID(task);
        assert(idris_sdl3_asyncOutcomeFileID(task) == f);
        assert(idris_sdl3_asyncOutcomeResult(task) == 0);
        if (id == first || id == second) {
            assert(idris_sdl3_asyncOutcomeKind(task) == 1);
            assert(idris_sdl3_asyncOutcomeTransferred(task) == 2);
            unsigned bit = id == first ? 1u : 2u;
            assert(!(seen & bit));
            seen |= bit;
        } else {
            assert(id == close && idris_sdl3_asyncOutcomeKind(task) == 2 && !(seen & 4));
            seen |= 4;
        }
        idris_sdl3_asyncRelease(q, task);
    }
    assert(seen == 7 && !idris_sdl3_asyncQueueBytes(q) && !idris_sdl3_asyncQueueCount(q));
    f = idris_sdl3_asyncFileOpen(q, path, 0);
    assert(f && idris_sdl3_asyncFileSize(q, f) == 4);
    assert(!idris_sdl3_asyncSubmitRead(q, f, UINT64_MAX, 2));
    uint64_t read = idris_sdl3_asyncSubmitRead(q, f, 0, 4);
    assert(read);
    void *task = await_async(q);
    assert(idris_sdl3_asyncOutcomeID(task) == read &&
           idris_sdl3_asyncOutcomeResult(task) == 0 &&
           idris_sdl3_asyncOutcomeRequested(task) == 4 &&
           idris_sdl3_asyncOutcomeTransferred(task) == 4);
    uint8_t data[4] = {0};
    assert(!idris_sdl3_asyncCopyRead(task, 3, data, 4, 0, 2));
    assert(!idris_sdl3_asyncCopyRead(task, 0, data, 4, 3, 2));
    assert(idris_sdl3_asyncCopyRead(task, 0, data, 4, 0, 4));
    assert(!memcmp(data, (uint8_t[]){0x12, 0x34, 0x56, 0x78}, 4));
    idris_sdl3_asyncRelease(q, task);
    uint64_t load = idris_sdl3_asyncSubmitLoad(q, path);
    assert(load);
    task = await_async(q);
    assert(idris_sdl3_asyncOutcomeID(task) == load && idris_sdl3_asyncOutcomeKind(task) == 3 &&
           idris_sdl3_asyncOutcomeResult(task) == 0 && idris_sdl3_asyncOutcomeTransferred(task) == 4);
    assert(idris_sdl3_asyncCopyRead(task, 0, data, 4, 0, 4));
    assert(!memcmp(data, (uint8_t[]){0x12, 0x34, 0x56, 0x78}, 4));
    idris_sdl3_asyncRelease(q, task);
    /* Automatic cleanup drains outstanding ordinary and convenience reads. */
    assert(idris_sdl3_asyncSubmitRead(q, f, 0, 4));
    assert(idris_sdl3_asyncSubmitLoad(q, path));
    assert(idris_sdl3_asyncQueueDestroy(q));

    q = idris_sdl3_asyncQueueCreate(1, 1, 1);
    assert(q);
    f = idris_sdl3_asyncFileOpen(q, path, 2);
    assert(f);
    uint8_t final = 0x99;
    assert(idris_sdl3_asyncSubmitWrite(q, f, 0, &final, 1, 0, 1));
    assert(idris_sdl3_asyncQueueDestroy(q));
    q = idris_sdl3_asyncQueueCreate(1, 1, 1);
    f = idris_sdl3_asyncFileOpen(q, path, 0);
    assert(f && idris_sdl3_asyncSubmitRead(q, f, 0, 1));
    task = await_async(q);
    assert(idris_sdl3_asyncCopyRead(task, 0, data, sizeof(data), 0, 1) && data[0] == 0x99);
    idris_sdl3_asyncRelease(q, task);
    assert(idris_sdl3_asyncQueueDestroy(q));
    assert(idris_sdl3_fsRemovePath(path));
    assert(idris_sdl3_fsRemovePath(root));
}

static void remaining_checks(void)
{
    void *epoch = idris_sdl3_timeToDate(0, 0);
    assert(epoch && idris_sdl3_snapshotInt(epoch, 0) == 1970 &&
           idris_sdl3_snapshotInt(epoch, 1) == 1 && idris_sdl3_snapshotInt(epoch, 7) == 4);
    idris_sdl3_free(epoch);
    void *fraction = idris_sdl3_timeToDate(-1, 0);
    assert(fraction && idris_sdl3_snapshotInt(fraction, 0) == 1969 &&
           idris_sdl3_snapshotInt(fraction, 5) == 59 && idris_sdl3_snapshotInt(fraction, 6) == 999999999);
    idris_sdl3_free(fraction);
    void *ticks = idris_sdl3_dateToTime(1970, 1, 1, 1, 0, 0, 123, 3600);
    assert(ticks && idris_sdl3_snapshotInt(ticks, 0) == 123);
    idris_sdl3_free(ticks);
    assert(!idris_sdl3_dateToTime(1900, 2, 29, 0, 0, 0, 0, 0));
    assert(idris_sdl3_timeDaysInMonth(2000, 2) == 29);

    void *env = idris_sdl3_environmentCreate(0);
    assert(env && idris_sdl3_environmentSet(env, "TEST", "value", 1));
    char *value = idris_sdl3_environmentGet(env, "TEST");
    assert(value && !strcmp(value, "value"));
    idris_sdl3_freeString(value);
    assert(!idris_sdl3_environmentList(env, 0));
    void *entries = idris_sdl3_environmentList(env, 1);
    assert(entries && idris_sdl3_environmentListCount(entries) == 1);
    idris_sdl3_environmentListFree(entries);
    assert(idris_sdl3_environmentUnset(env, "TEST"));
    idris_sdl3_environmentDestroy(env);

    uint8_t data[] = "123456789";
    void *crc = idris_sdl3_checksumCRC32(data, 9, 0, 9, 0);
    assert(crc && (uint32_t)idris_sdl3_snapshotInt(crc, 0) == UINT32_C(0xcbf43926));
    idris_sdl3_free(crc);
    assert(!idris_sdl3_checksumCRC32(data, 9, 8, 2, 0));
    void *rnd = idris_sdl3_randomBelow(UINT64_C(18446744073709551615), 17);
    assert(rnd && idris_sdl3_randomSnapshot(rnd, 1) < 17);
    idris_sdl3_free(rnd);
    assert(!idris_sdl3_randomBelow(0, 0));

#ifdef __APPLE__
    const char *fixture = "./test-shared-fixture.dylib";
#else
    const char *fixture = "./test-shared-fixture.so";
#endif
    void *object = idris_sdl3_sharedLoad(fixture);
    assert(object);
    assert(!idris_sdl3_sharedSymbol(object, "missing_test_symbol"));
    void *slot = idris_sdl3_sharedSymbol(object, "idris_sdl3_test_export");
    assert(slot);
    int (*call)(void) = (int (*)(void))*(SDL_FunctionPointer *)slot;
    assert(call() == 42);
    idris_sdl3_free(slot);
    idris_sdl3_sharedUnload(object);
}

static void platform_checks(void)
{
    assert(idris_sdl3_appLoopEnter());
    assert(!idris_sdl3_appLoopEnter());
    idris_sdl3_appLoopLeave();
    assert(idris_sdl3_appLoopEnter());
    idris_sdl3_appLoopLeave();
    assert(!idris_sdl3_hostLifecycle(UINT32_MAX));
    char *name = idris_sdl3_platformName();
    assert(name && *name);
    idris_sdl3_freeString(name);
    (void)idris_sdl3_platformSandbox();
    assert(idris_sdl3_platformFormFactor() <= 10);
    (void)idris_sdl3_logicalCPUCores();
    (void)idris_sdl3_cpuCacheLineSize();
    (void)idris_sdl3_systemRAM();
    (void)idris_sdl3_systemPageSize();
    assert(idris_sdl3_simdAlignment() > 0);
    for (uint32_t i = 0; i < 14; ++i) assert(idris_sdl3_cpuFeature(i) <= 1);
    assert(!idris_sdl3_cpuFeature(UINT32_MAX));
    void *power = idris_sdl3_platformPower();
    if (power) {
        int64_t state = idris_sdl3_snapshotInt(power, 0);
        int64_t percent = idris_sdl3_snapshotInt(power, 2);
        assert(state >= 0 && state <= 4);
        assert(idris_sdl3_snapshotInt(power, 1) >= -1);
        assert(percent >= -1 && percent <= 100);
        idris_sdl3_free(power);
    } else {
        puts("SKIP: native power information unavailable");
    }
    assert(!idris_sdl3_platformLocales(UINT32_MAX));
    void *locales = idris_sdl3_platformLocales(256);
    if (locales) {
        uint32_t count = idris_sdl3_platformLocaleCount(locales);
        assert(count <= 256);
        for (uint32_t i = 0; i < count; ++i) {
            char *language = idris_sdl3_platformLocaleLanguage(locales, i);
            assert(language && *language);
            idris_sdl3_freeString(language);
            if (idris_sdl3_platformLocaleHasCountry(locales, i)) {
                char *country = idris_sdl3_platformLocaleCountry(locales, i);
                assert(country);
                idris_sdl3_freeString(country);
            }
        }
        assert(!idris_sdl3_platformLocaleLanguage(locales, count));
        idris_sdl3_platformLocalesFree(locales);
    } else {
        puts("SKIP: native preferred locales unavailable");
    }
    char *old = idris_sdl3_appMetadataGet(3);
    assert(idris_sdl3_appMetadataSet(3, "Idris2 caf\xc3\xa9", 1));
    char *creator = idris_sdl3_appMetadataGet(3);
    assert(creator && strcmp(creator, "Idris2 caf\xc3\xa9") == 0);
    idris_sdl3_freeString(creator);
    assert(idris_sdl3_appMetadataSet(3, "", 0));
    assert(!idris_sdl3_appMetadataGet(3));
    if (old) {
        assert(idris_sdl3_appMetadataSet(3, old, 1));
        idris_sdl3_freeString(old);
    }
    assert(!idris_sdl3_appMetadataSet(UINT32_MAX, "", 0));
    assert(!idris_sdl3_platformMessageBox(UINT32_MAX, "", ""));
    if (!idris_sdl3_platformAndroidSupported()) {
        assert(idris_sdl3_platformAndroidSDK() == -1);
        assert(!idris_sdl3_platformAndroidPath(0));
        assert(!idris_sdl3_platformAndroidStorage());
    }
    /* Deliberately do not launch URLs, display dialogs, modify the system
     * clipboard or synthesize actual host lifecycle transitions. */
}

int main(void)
{
    SDL_SetMainReady();
    assert(idris_sdl3_isMainThread());
    assert(idris_sdl3_shimABIFingerprint() == IDRIS_SDL3_ABI_FINGERPRINT);
    assert(idris_sdl3_compiledVersion() >= IDRIS_SDL3_MIN_VERSION);
    assert(idris_sdl3_runtimeVersion() >= idris_sdl3_compiledVersion());
    assert(idris_sdl3_runtimeVersion() < IDRIS_SDL3_MAX_VERSION_EXCLUSIVE);
    assert(idris_sdl3_canShutdown());
    idris_sdl3_leaveScope();
    assert(idris_sdl3_canShutdown());
    assert(SDL_GetError()[0] != '\0');
    idris_sdl3_clearError();
    idris_sdl3_enterScope();
    assert(!idris_sdl3_canShutdown());
    idris_sdl3_leaveScope();
    assert(idris_sdl3_canShutdown());
    assert(idris_sdl3_sizeTBits() == sizeof(size_t) * 8);
    assert(idris_sdl3_echoSigned(INT64_MIN) == INT64_MIN);
    assert(idris_sdl3_echoUnsigned(UINT64_MAX) == UINT64_MAX);
    assert(idris_sdl3_echoDouble(-1.25) == -1.25);
    assert(idris_sdl3_callbackProbe(increment, 41) == 42);
    char *text = idris_sdl3_echoString("SDL %s caf\xc3\xa9");
    assert(text && strcmp(text, "SDL %s caf\xc3\xa9") == 0);
    idris_sdl3_freeString(text);
    idris_sdl3_setError("literal %s");
    text = idris_sdl3_getError();
    assert(text && strcmp(text, "literal %s") == 0);
    idris_sdl3_clearError();
    assert(strcmp(text, "literal %s") == 0);
    idris_sdl3_freeString(text);

    uint32_t flags = idris_sdl3_initFlag(5);
    assert(flags == SDL_INIT_EVENTS);
    assert(idris_sdl3_initSubSystem(flags));
    assert(idris_sdl3_initSubSystem(flags));
    idris_sdl3_quitSubSystem(flags);
    assert(idris_sdl3_wasInit(flags) == flags);
    idris_sdl3_quitSubSystem(flags);
    assert(idris_sdl3_wasInit(flags) == 0);

    uint32_t props = idris_sdl3_createProperties();
    assert(props != 0);
    assert(idris_sdl3_setStringProperty(props, "test", "hello"));
    assert(idris_sdl3_propertyType(props, "test") == 2);
    text = idris_sdl3_getStringProperty(props, "test");
    assert(text && strcmp(text, "hello") == 0);
    assert(idris_sdl3_setNumberProperty(props, "test", INT64_MIN));
    assert(idris_sdl3_getNumberProperty(props, "test", 0) == INT64_MIN);
    assert(strcmp(text, "hello") == 0);
    idris_sdl3_freeString(text);
    assert(idris_sdl3_setFloatProperty(props, "float", 1.25));
    assert(idris_sdl3_getFloatProperty(props, "float", 0) == 1.25);
    assert(!idris_sdl3_setFloatProperty(props, "float", 1.0e100));
    assert(idris_sdl3_getFloatProperty(props, "float", 0) == 1.25);
    idris_sdl3_setError("old error");
    assert(!idris_sdl3_getStringProperty(props, "missing"));
    assert(SDL_GetError()[0] == '\0');
    assert(idris_sdl3_setBooleanProperty(props, "bool", 1));
    assert(idris_sdl3_getBooleanProperty(props, "bool", 0) == 1);
    assert(idris_sdl3_clearProperty(props, "test"));
    assert(!idris_sdl3_hasProperty(props, "test"));
    idris_sdl3_destroyProperties(props);

    void *buffer = idris_sdl3_alloc(16);
    assert(buffer);
    for (uint64_t i = 0; i < 16; ++i) assert(idris_sdl3_readByte(buffer, i) == 0);
    idris_sdl3_writeByte(buffer, 15, 255);
    assert(idris_sdl3_readByte(buffer, 15) == 255);
    idris_sdl3_free(buffer);
    buffer = idris_sdl3_alloc(0);
    assert(buffer);
    idris_sdl3_free(buffer);

    idris_sdl3_enterScope();
    assert(!idris_sdl3_canShutdown());
    idris_sdl3_leaveScope();
    assert(idris_sdl3_canShutdown());
    uint64_t start = idris_sdl3_ticksNS();
    idris_sdl3_delay(1);
    assert(idris_sdl3_ticksNS() >= start);
    uint32_t video = idris_sdl3_initFlag(1);
    assert(idris_sdl3_videoDriverCount() > 0);
    assert(idris_sdl3_initSubSystem(video));
    text = idris_sdl3_currentVideoDriver();
    assert(text && text[0]);
    idris_sdl3_freeString(text);

    void *displays = idris_sdl3_displayList();
    assert(displays && idris_sdl3_displayListCount(displays) > 0);
    uint32_t primary = idris_sdl3_primaryDisplay();
    assert(primary != 0);
    assert(idris_sdl3_displayListAt(displays, 0) != 0);
    idris_sdl3_free(displays);
    void *bounds = idris_sdl3_displayBounds(primary);
    assert(bounds && idris_sdl3_snapshotInt(bounds, 2) > 0);
    assert(idris_sdl3_snapshotInt(bounds, 3) > 0);
    idris_sdl3_free(bounds);

    void *mode = idris_sdl3_desktopDisplayMode(primary);
    assert(mode && idris_sdl3_modeWidth(mode) > 0);
    assert(idris_sdl3_modeHeight(mode) > 0);
    /* The desktop mode is borrowed and must not be freed. */
    void *modes = idris_sdl3_fullscreenDisplayModes(primary);
    assert(modes);
    if (idris_sdl3_modeListCount(modes) > 0) {
        mode = idris_sdl3_modeListAt(modes, 0);
        assert(mode && idris_sdl3_modeDisplay(mode) == primary);
    }
    idris_sdl3_free(modes);

    uint64_t hidden = idris_sdl3_windowFlag(3);
    uint64_t resizable = idris_sdl3_windowFlag(5);
    assert(hidden == SDL_WINDOW_HIDDEN && resizable == SDL_WINDOW_RESIZABLE);
    void *window = idris_sdl3_createWindow("Phase 2A", 320, 240, hidden | resizable);
    assert(window);
    uint32_t window_id = idris_sdl3_windowId(window);
    assert(window_id != 0);
    assert(idris_sdl3_windowFlags(window) & hidden);
    assert(idris_sdl3_setWindowTitle(window, "SDL3 caf\xc3\xa9"));
    text = idris_sdl3_windowTitle(window);
    assert(text && strcmp(text, "SDL3 caf\xc3\xa9") == 0);
    idris_sdl3_freeString(text);
    void *size = idris_sdl3_windowSize(window);
    assert(size && idris_sdl3_snapshotInt(size, 0) > 0);
    assert(idris_sdl3_snapshotInt(size, 1) > 0);
    idris_sdl3_free(size);
    size = idris_sdl3_windowPixelSize(window);
    assert(size && idris_sdl3_snapshotInt(size, 0) > 0);
    idris_sdl3_free(size);
    void *windows = idris_sdl3_windowList();
    assert(windows && idris_sdl3_windowListCount(windows) == 1);
    assert(idris_sdl3_windowListId(windows, 0) == window_id);
    idris_sdl3_free(windows);
    assert(idris_sdl3_renderDriverCount() > 0);
    void *renderer = idris_sdl3_createRenderer(window, 0, "software");
    assert(renderer);
    text = idris_sdl3_rendererName(renderer);
    assert(text && strcmp(text, "software") == 0);
    idris_sdl3_freeString(text);
    size = idris_sdl3_renderOutputSize(renderer);
    assert(size && idris_sdl3_snapshotInt(size, 0) > 0);
    idris_sdl3_free(size);
    uint32_t rgba = idris_sdl3_packedPixelFormat(0);
    assert(rgba == SDL_PIXELFORMAT_RGBA32);
    void *texture = idris_sdl3_createTexture(renderer, rgba, 1, 2, 2);
    void *target = idris_sdl3_createTexture(renderer, rgba, 2, 16, 16);
    assert(texture && target);
    assert(idris_sdl3_textureBelongsTo(renderer, texture));
    const uint8_t pixels[24] = {
        255, 0, 0, 255, 255, 0, 0, 255, 1, 2, 3, 4,
        0, 255, 0, 255, 0, 255, 0, 255, 5, 6, 7, 8
    };
    assert(!idris_sdl3_uploadTexture(texture, 0, 0, 2, 2, (void *)pixels, 23, 12, 0));
    assert(!idris_sdl3_uploadTexture(texture, 0, 0, 2, 2, (void *)pixels, 24, 7, 1));
    assert(!idris_sdl3_uploadTexture(texture, 1, 0, 2, 2, (void *)pixels, 24, 12, 0));
    assert(idris_sdl3_uploadTexture(texture, 0, 0, 2, 2, (void *)pixels, 24, 12, 0));
    assert(idris_sdl3_uploadTexture(texture, 0, 0, 2, 2, (void *)pixels, 24, 12, 1));
    assert(idris_sdl3_setTextureScaleMode(texture, 0));
    assert(idris_sdl3_setTextureBlendMode(texture, idris_sdl3_blendMode(0)));
    assert(idris_sdl3_setRenderTarget(renderer, target));
    assert(idris_sdl3_renderTarget(renderer) == target);
    assert(idris_sdl3_setRenderDrawColor(renderer, 0, 0, 0, 255));
    assert(idris_sdl3_renderClear(renderer));
    assert(idris_sdl3_renderTexture(renderer, texture, 1, 0, 0, 0, 0,
                                    0, 0, 0, 2, 2));
    void *color = idris_sdl3_readRenderPixel(renderer, 0, 0);
    assert(color && idris_sdl3_snapshotInt(color, 0) == 255);
    assert(idris_sdl3_snapshotInt(color, 1) == 0 && idris_sdl3_snapshotInt(color, 2) == 0);
    idris_sdl3_free(color);
    color = idris_sdl3_readRenderPixel(renderer, 0, 1);
    assert(color && idris_sdl3_snapshotInt(color, 0) == 0);
    assert(idris_sdl3_snapshotInt(color, 1) == 255 && idris_sdl3_snapshotInt(color, 2) == 0);
    idris_sdl3_free(color);
    assert(!idris_sdl3_renderTexture(renderer, target, 1, 0, 0, 0, 0,
                                     1, 0, 0, 0, 0));
    void *vertices = idris_sdl3_allocateVertices(3);
    assert(vertices);
    assert(idris_sdl3_setVertex(vertices, 0, 4, 4, 0, 0, 255, 255, 0, 0));
    assert(idris_sdl3_setVertex(vertices, 1, 12, 4, 0, 0, 255, 255, 0, 0));
    assert(idris_sdl3_setVertex(vertices, 2, 4, 12, 0, 0, 255, 255, 0, 0));
    assert(idris_sdl3_renderGeometry(renderer, vertices, 3));
    idris_sdl3_free(vertices);
    color = idris_sdl3_readRenderPixel(renderer, 5, 5);
    assert(color && idris_sdl3_snapshotInt(color, 2) == 255);
    idris_sdl3_free(color);
    assert(idris_sdl3_setWindowRenderTarget(renderer));
    assert(!idris_sdl3_renderTarget(renderer));
    assert(idris_sdl3_setRenderDrawColor(renderer, 10, 20, 30, 255));
    assert(idris_sdl3_renderClear(renderer));
    assert(idris_sdl3_renderPresent(renderer));
    void *cpu = idris_sdl3_createSurface(2, 2, rgba);
    assert(cpu);
    int64_t *meta = idris_sdl3_surfaceInfo(cpu);
    assert(meta && meta[0] == 2 && meta[1] == 2 && meta[2] >= 8);
    idris_sdl3_free(meta);
    int64_t *formatInfo = idris_sdl3_pixelFormatInfo(rgba);
    assert(formatInfo && formatInfo[1] == 4 && formatInfo[8]);
    idris_sdl3_free(formatInfo);
    assert(idris_sdl3_writeSurfacePixel(cpu, 0, 0, 255, 0, 0, 255));
    assert(!idris_sdl3_writeSurfacePixel(cpu, 2, 0, 0, 0, 0, 0));
    uint8_t rows[24];
    memset(rows, 0xAA, sizeof(rows));
    assert(!idris_sdl3_surfaceCopyRows(cpu, rows, sizeof(rows), 7, 0));
    assert(!idris_sdl3_surfaceCopyRows(cpu, rows, sizeof(rows) - 1, 12, 0));
    assert(idris_sdl3_surfaceCopyRows(cpu, rows, sizeof(rows), 12, 0));
    assert(rows[0] == 255 && rows[1] == 0 && rows[3] == 255);
    assert(rows[8] == 0xAA && rows[20] == 0xAA);
    rows[0] = 0; rows[1] = 255;
    assert(idris_sdl3_surfaceCopyRows(cpu, rows, sizeof(rows), 12, 1));
    uint32_t rgb565 = idris_sdl3_surfaceFormat(8);
    void *converted = idris_sdl3_convertSurface(cpu, rgb565);
    assert(converted);
    color = idris_sdl3_readSurfacePixel(converted, 0, 0);
    assert(color && idris_sdl3_snapshotInt(color, 1) == 255);
    idris_sdl3_free(color);
    idris_sdl3_destroySurface(converted);
    uint16_t packed[4] = {0};
    assert(idris_sdl3_convertPixelBuffer(2, 2, rgba, rows, sizeof(rows), 12,
                                        rgb565, packed, sizeof(packed), 4));
    assert(!idris_sdl3_convertPixelBuffer(2, 2, rgba, rows, sizeof(rows), 12,
                                         rgb565, packed, sizeof(packed) - 1, 4));
    void *indexed = idris_sdl3_createSurface(2, 2, idris_sdl3_surfaceFormat(6));
    void *palette = idris_sdl3_createPalette(256);
    assert(indexed && palette);
    assert(idris_sdl3_setPaletteColor(palette, 1, 255, 0, 0, 255));
    assert(!idris_sdl3_setPaletteColor(palette, 256, 0, 0, 0, 0));
    assert(idris_sdl3_setSurfacePalette(indexed, palette));
    idris_sdl3_destroyPalette(palette);
    assert(idris_sdl3_fillSurfaceRect(indexed, 1, 0, 0, 0, 0, 1));
    color = idris_sdl3_readSurfacePixel(indexed, 0, 0);
    assert(color && idris_sdl3_snapshotInt(color, 0) == 255);
    idris_sdl3_free(color);
    idris_sdl3_destroySurface(indexed);
    assert(idris_sdl3_writeSurfacePixel(cpu, 0, 0, 255, 0, 0, 255));
    void *from_surface = idris_sdl3_createTextureFromSurface(renderer, cpu);
    assert(from_surface);
    idris_sdl3_destroySurface(cpu);
    assert(idris_sdl3_setTextureBlendMode(from_surface, idris_sdl3_blendMode(0)));
    assert(idris_sdl3_setRenderTarget(renderer, target));
    assert(idris_sdl3_renderTexture(renderer, from_surface, 1, 0, 0, 0, 0,
                                    0, 0, 0, 2, 2));
    void *readback = idris_sdl3_renderReadSurface(renderer, 0, 0, 0, 2, 2);
    assert(readback);
    color = idris_sdl3_readSurfacePixel(readback, 0, 0);
    assert(color && idris_sdl3_snapshotInt(color, 0) == 255);
    idris_sdl3_free(color);
    idris_sdl3_destroySurface(readback);
    assert(idris_sdl3_setWindowRenderTarget(renderer));
    idris_sdl3_destroyTexture(from_surface);
    idris_sdl3_destroyTexture(target);
    idris_sdl3_destroyTexture(texture);
    idris_sdl3_destroyRenderer(renderer);
    idris_sdl3_destroyWindow(window);
    windows = idris_sdl3_windowList();
    assert(windows && idris_sdl3_windowListCount(windows) == 0);
    idris_sdl3_free(windows);
    idris_sdl3_quitSubSystem(video);
    assert(idris_sdl3_wasInit(video) == 0);

    event_checks();
    device_checks();
    audio_checks();
    io_checks();
    filesystem_checks();
    storage_checks();
    retained_callback_checks();
    threading_checks();
    async_checks();
    platform_checks();
    remaining_checks();
    gpu_checks();
    idris_sdl3_quit();
    puts("Native SDL3 foundation, video, rendering, surface, event, device, audio, GPU, I/O, filesystem, storage, callback, threading, async I/O lifecycle and remaining API checks PASSED");
    return 0;
}
