/* Tests the actual helper source without SDL, native dialogs or clipboard access. */
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { const char *language, *country; } SDL_Locale;
typedef struct MockLocales {
    SDL_Locale *items[3];
    SDL_Locale locales[2];
    char de[3], en[3], DE[3];
} MockLocales;
typedef enum {
    SDL_POWERSTATE_ERROR=-1, SDL_POWERSTATE_UNKNOWN, SDL_POWERSTATE_ON_BATTERY,
    SDL_POWERSTATE_NO_BATTERY, SDL_POWERSTATE_CHARGING, SDL_POWERSTATE_CHARGED
} SDL_PowerState;
typedef unsigned SDL_MessageBoxFlags;
typedef struct SDL_Window { int marker; } SDL_Window;
#define SDL_MESSAGEBOX_INFORMATION 1u
#define SDL_MESSAGEBOX_WARNING 2u
#define SDL_MESSAGEBOX_ERROR 4u
#define SDL_PROP_APP_METADATA_NAME_STRING "name"
#define SDL_PROP_APP_METADATA_VERSION_STRING "version"
#define SDL_PROP_APP_METADATA_IDENTIFIER_STRING "identifier"
#define SDL_PROP_APP_METADATA_CREATOR_STRING "creator"
#define SDL_PROP_APP_METADATA_COPYRIGHT_STRING "copyright"
#define SDL_PROP_APP_METADATA_URL_STRING "url"
#define SDL_PROP_APP_METADATA_TYPE_STRING "type"

static unsigned allocations, fail_at, dialog_calls;
static int locale_count=2, power_seconds=-1, power_percent=-1;
static SDL_PowerState power_state=SDL_POWERSTATE_UNKNOWN;
static bool invalid_locale, clipboard_error, last_primary;
static const char *clipboard_result="";
static const char *error_text="";
static SDL_MessageBoxFlags last_flags;
static SDL_Window *last_parent;

static void *SDL_malloc(size_t size)
{
    if (fail_at && --fail_at == 0) { error_text="allocation failure"; return NULL; }
    void *ptr=malloc(size);
    if (ptr) ++allocations;
    return ptr;
}
static void SDL_free(void *ptr)
{
    if (ptr) { assert(allocations); --allocations; free(ptr); }
}
static bool SDL_SetError(const char *text, ...) { error_text=text; return false; }
static const char *SDL_GetError(void) { return error_text; }
static bool SDL_ClearError(void) { error_text=""; return true; }
static SDL_Locale **SDL_GetPreferredLocales(int *count)
{
    MockLocales *block=SDL_malloc(sizeof(*block));
    if (!block) return NULL;
    strcpy(block->de,"de"); strcpy(block->en,"en"); strcpy(block->DE,"DE");
    block->locales[0]=(SDL_Locale){block->de,block->DE};
    block->locales[1]=(SDL_Locale){invalid_locale ? NULL : block->en,NULL};
    block->items[0]=&block->locales[0];
    block->items[1]=&block->locales[1];
    block->items[2]=NULL;
    *count=locale_count;
    return block->items;
}
static SDL_PowerState SDL_GetPowerInfo(int *seconds,int *percent)
{
    *seconds=power_seconds;
    *percent=power_percent;
    if (power_state==SDL_POWERSTATE_ERROR) SDL_SetError("power error");
    return power_state;
}
static char *mock_clipboard(bool primary)
{
    last_primary=primary;
    if (clipboard_error) SDL_SetError("clipboard unavailable");
    char *value=SDL_malloc(strlen(clipboard_result)+1);
    if (value) strcpy(value,clipboard_result);
    return value;
}
static char *SDL_GetClipboardText(void) { return mock_clipboard(false); }
static char *SDL_GetPrimarySelectionText(void) { return mock_clipboard(true); }
static bool SDL_ShowSimpleMessageBox(SDL_MessageBoxFlags flags,const char *title,const char *message,SDL_Window *parent)
{
    assert(title && message);
    last_flags=flags;
    last_parent=parent;
    ++dialog_calls;
    return true;
}

#include "../scripts/platform-bridge.c"

int main(void)
{
    assert(!platform_locales(4097));
    assert(!platform_locales(1) && !allocations);
    IdrisLocaleList *locales=platform_locales(2);
    assert(locales && locales->count==2 && allocations==2);
    assert(!strcmp(locales->locales[0]->language,"de"));
    assert(!strcmp(locales->locales[0]->country,"DE"));
    assert(!strcmp(locales->locales[1]->language,"en") && !locales->locales[1]->country);
    platform_locales_free(locales);
    assert(!allocations);
    fail_at=1;
    assert(!platform_locales(2) && !allocations);
    fail_at=2;
    assert(!platform_locales(2) && !allocations);
    invalid_locale=true;
    assert(!platform_locales(2) && !allocations);
    invalid_locale=false;
    locale_count=-1;
    assert(!platform_locales(2) && !allocations);
    locale_count=0;
    locales=platform_locales(0);
    assert(locales && locales->count==0);
    platform_locales_free(locales);
    assert(!allocations);

    int64_t *power=platform_power();
    assert(power && power[0]==0 && power[1]==-1 && power[2]==-1);
    SDL_free(power);
    power_state=SDL_POWERSTATE_ON_BATTERY;
    power_seconds=0;
    power_percent=0;
    power=platform_power();
    assert(power && power[0]==1 && power[1]==0 && power[2]==0);
    SDL_free(power);
    power_state=SDL_POWERSTATE_CHARGING;
    power_percent=1000;
    power=platform_power();
    assert(power && power[0]==3 && power[2]==-1);
    SDL_free(power);
    power_state=SDL_POWERSTATE_ERROR;
    assert(!platform_power() && !allocations && !strcmp(SDL_GetError(),"power error"));
    power_state=SDL_POWERSTATE_CHARGED;
    fail_at=1;
    assert(!platform_power() && !allocations);

    const char *keys[]={"name","version","identifier","creator","copyright","url","type"};
    for (unsigned i=0;i<7;++i) assert(!strcmp(platform_metadata_key(i),keys[i]));
    assert(!platform_metadata_key(7));
    assert(!platform_loop_active);
    platform_loop_active=true;
    assert(platform_loop_active);
    platform_loop_active=false;

    SDL_SetError("stale error");
    char *value=platform_clipboard_text(false);
    assert(value && !*value && !last_primary && !*SDL_GetError());
    SDL_free(value);
    clipboard_result="café";
    value=platform_clipboard_text(true);
    assert(value && !strcmp(value,"café") && last_primary);
    SDL_free(value);
    clipboard_result="";
    clipboard_error=true;
    assert(!platform_clipboard_text(true) && !allocations);
    clipboard_error=false;
    fail_at=1;
    assert(!platform_clipboard_text(false) && !allocations);

    SDL_Window window={1};
    assert(platform_message_box(0,"info","message",NULL));
    assert(last_flags==SDL_MESSAGEBOX_INFORMATION && !last_parent);
    assert(platform_message_box(1,"warning","message",&window));
    assert(last_flags==SDL_MESSAGEBOX_WARNING && last_parent==&window);
    assert(platform_message_box(2,"error","message",NULL));
    assert(last_flags==SDL_MESSAGEBOX_ERROR);
    assert(!platform_message_box(3,"invalid","message",NULL) && dialog_calls==3);
    assert(!allocations);
    puts("Native platform bridge mock checks PASSED");
    return 0;
}
