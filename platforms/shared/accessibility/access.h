#pragma once
#include <SDL3/SDL.h>

#ifdef __cplusplus
extern "C" {
#endif

enum { MOI_LABEL, MOI_BUTTON, MOI_CHECKBOX, MOI_FIELD, MOI_SCROLL,
       MOI_SWITCH, MOI_RADIO, MOI_SLIDER, MOI_PROGRESS, MOI_CHOICE, MOI_GROUP };
enum { MOI_ENABLED = 1, MOI_FOCUSED = 2, MOI_SELECTED = 4, MOI_CHECKED = 8,
       MOI_BACKWARD = 16, MOI_FORWARD = 32, MOI_SECRET = 64, MOI_MULTILINE = 128,
       MOI_INVALID = 256, MOI_LIVE = 512, MOI_HORIZONTAL = 1024 };

typedef struct {
    int id, role, flags;
    SDL_Rect bounds;
    char *name, *value;
    float minimum, maximum, current;
    int parent;
    char *description, *error;
    int start, end; // UTF-16 offsets, -1 if unavailable
    float step;
} MoiItem;

// Called on the SDL thread. Copy any snapshot data retained by the OS.
void moi_access_publish(SDL_Window *window, const MoiItem *items, int count);
void moi_access_close(void);
#ifdef MOI_LINUX
bool moi_access_pump(void);
#endif
// Platform callbacks enqueue an SDL event. Only the main loop enters Chez.
bool moi_access_action(int id, bool activate);
bool moi_access_progress(int id, float value);
bool moi_access_scroll(int id, bool forward);
bool moi_access_percent(int id, float percent);
// For selection, supply the observed field value and UTF-16 range.
// For replacement, supply the new UTF-8 value and -1 for both offsets.
bool moi_access_edit(int id, const char *value, int start, int end);

#ifdef __cplusplus
}
#endif
