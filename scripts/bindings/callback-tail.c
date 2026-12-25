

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
