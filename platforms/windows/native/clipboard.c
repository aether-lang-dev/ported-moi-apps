#include "input/clipboard.h"
#include "windowing/windows.h"
#include <windows.h>
static UINT html_format(void) { return RegisterClipboardFormatW(L"HTML Format"); }

static bool put(UINT type, const void *data, size_t n) {
    HGLOBAL block = GlobalAlloc(GMEM_MOVEABLE, n);
    void *p = block ? GlobalLock(block) : NULL;
    if (p) {
        SDL_memcpy(p, data, n);
        GlobalUnlock(block);
        if (SetClipboardData(type, block)) return true;
    }
    if (block) GlobalFree(block);
    return false;
}

int moi_put_html(const char *text, const char *html) {
    if (!SDL_strcmp(SDL_GetCurrentVideoDriver(), "dummy")) return moi_selection_write(text, html);
    const char *prefix = "<html><body><!--StartFragment-->";
    const char *suffix = "<!--EndFragment--></body></html>";
    const char *format = "Version:1.0\r\nStartHTML:%010d\r\nEndHTML:%010d\r\nStartFragment:%010d\r\nEndFragment:%010d\r\n";
    char header[160];
    int start = SDL_snprintf(header, sizeof(header), format, 0, 0, 0, 0);
    int first = start + (int)SDL_strlen(prefix), last = first + (int)SDL_strlen(html);
    SDL_snprintf(header, sizeof(header), format, start, last + (int)SDL_strlen(suffix), first, last);
    char *value = NULL;
    int n = SDL_asprintf(&value, "%s%s%s%s", header, prefix, html, suffix);
    int count = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, NULL, 0);
    wchar_t *wide = count ? SDL_malloc(count * sizeof(*wide)) : NULL;
    if (wide) MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, text, -1, wide, count);
    HWND owner = SDL_GetPointerProperty(SDL_GetWindowProperties(moi_primary_window()), SDL_PROP_WINDOW_WIN32_HWND_POINTER, NULL);
    int ok = 0;
    UINT type = html_format();
    if (type && owner && n > 0 && wide && OpenClipboard(owner)) {
        ok = EmptyClipboard() && put(CF_UNICODETEXT, wide, (SDL_wcslen(wide)+1)*sizeof(*wide))
            && put(type, value, n+1);
        CloseClipboard();
    }
    SDL_free(value);
    SDL_free(wide);
    return ok;
}

char *moi_read_html(void) {
    if (!SDL_strcmp(SDL_GetCurrentVideoDriver(), "dummy")) return moi_selection_read();
    char *result = NULL;
    if (!OpenClipboard(NULL)) return NULL;
    HANDLE h = GetClipboardData(html_format());
    SIZE_T size = h ? GlobalSize(h) : 0;
    const char *p = size && size <= 16777216 ? GlobalLock(h) : NULL;
    if (p) {
        // Clipboard memory belongs to another process. Bound the header
        // search and both UTF-8 byte offsets before copying the fragment.
        char header[513];
        size_t n = SDL_min(sizeof(header)-1, size);
        SDL_memcpy(header, p, n);
        header[n] = 0;
        char *a = SDL_strstr(header, "StartFragment:"), *b = SDL_strstr(header, "EndFragment:");
        if (a && b) {
            unsigned long start = SDL_strtoul(a+14, NULL, 10), end = SDL_strtoul(b+12, NULL, 10);
            if (start > 0 && start <= end && end <= size) result = SDL_strndup(p+start, end-start);
        }
        GlobalUnlock(h);
    }
    CloseClipboard();
    return result;
}
