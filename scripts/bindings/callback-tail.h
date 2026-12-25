
uint32_t idris_sdl3_fsEnumerateDirectory(const char *path, uint32_t (*callback)(void *));

uint32_t idris_sdl3_storageEnumerateDirectory(void *storage, const char *path, uint32_t (*callback)(void *));

uint32_t idris_sdl3_callbackProbe(uint32_t (*callback)(uint32_t), uint32_t value);
#endif
