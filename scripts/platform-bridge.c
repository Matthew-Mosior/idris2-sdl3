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
