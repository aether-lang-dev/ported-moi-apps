#include "input/clipboard.h"
#include <SDL3/SDL.h>

// SDL supplies selection callbacks on X11, Wayland and the dummy test driver.
typedef struct { char *plain, *html; } Selection;
static const void *SDLCALL read_selection(void *ctx, const char *type, size_t *n) {
    Selection *s = ctx;
    const char *value = !SDL_strcmp(type, "text/html") ? s->html : s->plain;
    *n = SDL_strlen(value);
    return value;
}
static void SDLCALL free_selection(void *ctx) {
    Selection *s = ctx;
    SDL_free(s->plain);
    SDL_free(s->html);
    SDL_free(s);
}
int moi_selection_write(const char *plain, const char *html) {
    static const char *types[] = {"text/html", "text/plain;charset=utf-8", "text/plain", "UTF8_STRING"};
    Selection *s = SDL_calloc(1, sizeof(*s));
    if (!s) return 0;
    s->plain = SDL_strdup(plain);
    s->html = SDL_strdup(html);
    if (!s->plain || !s->html) { free_selection(s); return 0; }
    return SDL_SetClipboardData(read_selection, free_selection, s, types, SDL_arraysize(types));
}
char *moi_selection_read(void) {
    size_t size = 0;
    void *bytes = SDL_GetClipboardData("text/html", &size);
    char *copy = bytes && size <= 16777216 ? SDL_strndup(bytes, size) : NULL;
    SDL_free(bytes);
    return copy;
}
