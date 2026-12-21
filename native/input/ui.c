#include "input/ui.h"
#include "rendering/canvas.h"
#include "runtime/platform.h"
#include "accessibility/access.h"
#include <scheme.h>
#ifdef __ANDROID__
#include "preedit.h"
#endif

static SDL_Window *window;
static SDL_Renderer *renderer;
static bool enabled;
static bool keyboard_requested;
static bool handle_back;
static void moi_ui_back(int state) { handle_back = state != 0; }
static enum { NONE, MOUSE, FINGER } capture;
static SDL_FingerID finger;
static SDL_TouchID touch;
static const char *kind;
static char *text;
static int edit_start, edit_length;
static int moi_ui_edit_start(void) { return edit_start; }
static int moi_ui_edit_length(void) { return edit_length; }
static void moi_ui_clear_composition(void) {
#ifdef __ANDROID__
    moi_preedit_reset(-1);
#else
    if (window && SDL_TextInputActive(window)) SDL_ClearComposition(window);
#endif
}
static float px, py, wheel_x, wheel_y;
static Uint64 input_timestamp;
static double moi_ui_input_seconds(void) { return (double)input_timestamp / 1e9; }
static double moi_ui_wheel_x(void) { return wheel_x; }
static double moi_ui_wheel_y(void) { return wheel_y; }
static Uint32 action_event;
static int visible_bottom;
static int bars;
// Visible bottom, support mask, four sets of L/T/R/B edges and density.
enum { DENSITY_DPI = 18, INSET_COUNT = 19 };
static int insets[INSET_COUNT];
static Uint32 inset_revision;
const int *moi_ui_insets(void) { return insets + 1; }
int moi_ui_density_dpi(void) { return insets[DENSITY_DPI]; }
static Uint32 moi_inset_revision(void) { return inset_revision; }
int moi_ui_visible_bottom(void) { return visible_bottom; }

#ifdef __ANDROID__
#include <jni.h>
// Coalesce layout callbacks. The SDL thread only observes complete snapshots.
static SDL_SpinLock inset_lock;
static jint pending[INSET_COUNT];
JNIEXPORT jboolean JNICALL Java_org_moi_scheme_MoiActivity_windowInsets(
    JNIEnv *env, jclass cls, jintArray edges) {
    (void)cls;
    if (!action_event || (*env)->GetArrayLength(env, edges) != INSET_COUNT) return JNI_FALSE;
    jint next[INSET_COUNT];
    (*env)->GetIntArrayRegion(env, edges, 0, INSET_COUNT, next);
    if ((*env)->ExceptionCheck(env)) return JNI_FALSE;
    SDL_LockSpinlock(&inset_lock);
    SDL_memcpy(pending, next, sizeof(next));
    SDL_UnlockSpinlock(&inset_lock);
    SDL_Event e;
    SDL_zero(e);
    e.type = action_event + 1;
    return SDL_PushEvent(&e) ? JNI_TRUE : JNI_FALSE;
}
#endif
static void moi_ui_bars(int appearance) {
    if (appearance == bars) return;
#ifdef __ANDROID__
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env) return;
    jobject activity = SDL_GetAndroidActivity();
    if (!activity) return;
    jclass cls = (*env)->GetObjectClass(env, activity);
    jmethodID apply = cls ? (*env)->GetMethodID(env, cls, "systemBars", "(I)V") : NULL;
    if (apply) (*env)->CallVoidMethod(env, activity, apply, (jint)appearance);
    if (cls) (*env)->DeleteLocalRef(env, cls);
    (*env)->DeleteLocalRef(env, activity);
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "moi: system bar appearance unavailable");
        return;
    }
#endif
    bars = appearance;
}

static int target;
static double progress;
static double moi_ui_progress(void) { return progress; }
static MoiItem *items;
static int count, capacity;
static bool failed;

static double moi_ui_interval(void) {
    int vsync = 0;
    return SDL_GetRenderVSync(renderer, &vsync) && vsync ? 0.0 : 1.0 / 60.0;
}

static int moi_ui_target(void) { return target; }

bool moi_access_action(int id, bool activate) {
    if (id <= 0) return false;
    SDL_Event e;
    SDL_zero(e);
    e.type = action_event;
    e.user.code = activate ? id : -id;
    return action_event && SDL_PushEvent(&e);
}

static bool queue_number(int id, float value, int offset) {
    if (!action_event || id <= 0 || SDL_isnan(value) || SDL_isinf(value)) return false;
    SDL_Event e;
    SDL_zero(e);
    e.type = action_event + offset;
    e.user.code = id;
    SDL_memcpy(&e.user.data1, &value, sizeof(value));
    return SDL_PushEvent(&e);
}

bool moi_access_progress(int id, float value) { return queue_number(id, value, 3); }
bool moi_access_percent(int id, float value) { return queue_number(id, value, 4); }

// Keep untrusted requests bounded. SDL only carries a ticket, so a dropped
// event never owns a string and cannot dereference a retired snapshot.
typedef struct { int id, start, end; char *value; Uint32 ticket; } AccessEdit;
static AccessEdit edits[32];
static SDL_SpinLock edits_lock;
static Uint32 edit_serial;

static void clear_edits(void) {
    SDL_LockSpinlock(&edits_lock);
    for (size_t i = 0; i < SDL_arraysize(edits); ++i) {
        SDL_free(edits[i].value);
        edits[i].value = NULL;
    }
    SDL_UnlockSpinlock(&edits_lock);
}

// Chez indexes Unicode scalar values. Both platform APIs index UTF-16.
static int convert_offset(const char *s, int offset, bool to_utf16) {
    int scalar = 0, units = 0;
    if (offset < 0) return -1;
    while ((to_utf16 ? scalar : units) < offset && *s) {
        units += SDL_StepUTF8(&s, NULL) > 0xffff ? 2 : 1;
        ++scalar;
    }
    return (to_utf16 ? scalar : units) == offset ? (to_utf16 ? units : scalar) : -1;
}

bool moi_access_edit(int id, const char *value, int start, int end) {
    if (!action_event || id <= 0 || !value || SDL_strlen(value) > 1048576) return false;
    if (start != -1 || end != -1) {
        start = convert_offset(value, start, false);
        end = convert_offset(value, end, false);
        if (start < 0 || end < start) return false;
    }
    char *copy = SDL_strdup(value);
    if (!copy) return false;
    SDL_Event e;
    SDL_zero(e);
    e.type = action_event + 5;
    SDL_LockSpinlock(&edits_lock);
    AccessEdit *slot = NULL;
    for (size_t i = 0; i < SDL_arraysize(edits); ++i)
        if (!edits[i].value) { slot = &edits[i]; break; }
    Uint32 ticket = ++edit_serial;
    if (slot) *slot = (AccessEdit){id, start, end, copy, ticket};
    SDL_UnlockSpinlock(&edits_lock);
    if (!slot) { SDL_free(copy); return false; }
    e.user.code = (Sint32)ticket;
    if (SDL_PushEvent(&e)) return true;
    SDL_LockSpinlock(&edits_lock);
    if (slot->ticket == ticket) { SDL_free(slot->value); slot->value = NULL; }
    SDL_UnlockSpinlock(&edits_lock);
    return false;
}

bool moi_access_scroll(int id, bool forward) {
    if (!action_event || id <= 0) return false;
    SDL_Event e;
    SDL_zero(e);
    e.type = action_event + 2;
    e.user.code = forward ? id : -id;
    return SDL_PushEvent(&e);
}

#ifdef __ANDROID__
JNIEXPORT jboolean JNICALL Java_org_moi_scheme_MoiActivity_progressAction(
    JNIEnv *env, jclass cls, jint id, jfloat value) {
    (void)env;
    (void)cls;
    return moi_access_progress(id, value);
}

JNIEXPORT jboolean JNICALL Java_org_moi_scheme_MoiActivity_scrollAction(
    JNIEnv *env, jclass cls, jint id, jboolean forward) {
    (void)env;
    (void)cls;
    return moi_access_scroll(id, forward);
}
#endif

static void moi_ui_item(int id, int role, int flags, const char *name, const char *value,
                        double x, double y, double w, double h,
                        double minimum, double maximum, double current, int parent,
                        const char *description, const char *error, int start, int end, double step) {
    if (failed) return;
    if (count == capacity) {
        int next = capacity ? capacity*2 : 16;
        MoiItem *p = SDL_realloc(items, sizeof(MoiItem)*next);
        if (!p) { failed = true; return; }
        items = p;
        capacity = next;
    }
    float left, top, right, bottom;
    if (!SDL_RenderCoordinatesToWindow(renderer, (float)x, (float)y, &left, &top) ||
        !SDL_RenderCoordinatesToWindow(renderer, (float)(x+w), (float)(y+h), &right, &bottom)) return;
    MoiItem *item = &items[count++];
    item->id = id;
    item->parent = parent;
    item->start = convert_offset(value, start, true);
    item->end = convert_offset(value, end, true);
    item->step = (float)step;
    item->role = role;
    item->minimum = (float)minimum;
    item->maximum = (float)maximum;
    item->current = (float)current;
    item->flags = flags;
    item->bounds.x = (int)left;
    item->bounds.y = (int)top;
    item->bounds.w = (int)SDL_ceilf(right) - item->bounds.x;
    item->bounds.h = (int)SDL_ceilf(bottom) - item->bounds.y;
    item->name = SDL_strdup(name);
    item->value = SDL_strdup(value);
    item->description = SDL_strdup(description);
    item->error = SDL_strdup(error);
    if (!item->name || !item->value || !item->description || !item->error) failed = true;
}

static void discard(void) {
    while (count > 0) {
        --count;
        SDL_free(items[count].name);
        SDL_free(items[count].value);
        SDL_free(items[count].description);
        SDL_free(items[count].error);
    }
    failed = false;
}

static void moi_ui_publish(void) {
    if (!failed) moi_access_publish(window, items, count);
    discard();
}

void moi_ui_rebind(SDL_Renderer *ren) { renderer = ren; }

void moi_ui_init(SDL_Window *win, SDL_Renderer *ren) {
    window = win;
    renderer = ren;
    enabled = false;
    keyboard_requested = false;
    handle_back = false;
    bars = -1;
    visible_bottom = 0;
    SDL_memset(insets, 0, sizeof(insets));
    ++inset_revision;
    capture = NONE;
}

void moi_ui_suspend(void) {
    clear_edits();
    capture = NONE;
    keyboard_requested = false;
    if (enabled && SDL_TextInputActive(window)) SDL_StopTextInput(window);
}

void moi_ui_destroy(void) {
    moi_ui_suspend();
#ifdef __ANDROID__
    moi_preedit_close();
#endif
    if (enabled) moi_access_close();
    discard();
    SDL_free(items);
    items = NULL;
    capacity = 0;
    SDL_free(text);
    text = NULL;
}

static void moi_ui_enable(void) {
    action_event = SDL_RegisterEvents(6);
#ifdef __ANDROID__
    moi_preedit_init();
#endif
    enabled = true;
}
static const char *moi_ui_kind(void) { return kind; }
static const char *moi_ui_text(void) { return text ? text : ""; }
static double moi_ui_x(void) { return px; }
static double moi_ui_y(void) { return py; }

static int active_mode;
static int shifted;
static int moi_ui_shift(void) { return shifted; }

static void moi_ui_keyboard(double x, double y, double w, double h, double caret, int mode, int owner) {
#ifdef __ANDROID__
    static int previous_owner;
    bool transfer = previous_owner != owner || mode != active_mode;
    previous_owner = owner;
#else
    (void)owner;
#endif
    if (w <= 0 || h <= 0) {
        keyboard_requested = false;
        if (SDL_TextInputActive(window)) SDL_StopTextInput(window);
        return;
    }
    float left, top, right, bottom;
    if (!SDL_RenderCoordinatesToWindow(renderer, (float)x, (float)y, &left, &top) ||
        !SDL_RenderCoordinatesToWindow(renderer, (float)(x+w), (float)(y+h), &right, &bottom)) return;
    SDL_Rect area = {(int)left, (int)top, SDL_max(1,(int)(right-left)), SDL_max(1,(int)(bottom-top))};
    SDL_SetTextInputArea(window, &area, (int)(SDL_clamp(caret/w, 0., 1.) * area.w));
#ifdef __ANDROID__
    // Hiding then immediately showing Gboard loses the second request.
    // Restart its input connection in place, including between two fields
    // of the same type so suggestions cannot rewrite a different value.
    if (transfer && keyboard_requested && visible_bottom && SDL_TextInputActive(window)) {
        moi_preedit_reset(mode);
        active_mode = mode;
    }
#endif
    if (active_mode != mode) {
        if (SDL_TextInputActive(window)) SDL_StopTextInput(window);
        keyboard_requested = false;
        active_mode = mode;
    }
    // A redraw after Android Back must not reopen a dismissed keyboard.
    if (keyboard_requested) return;
    if (SDL_TextInputActive(window)) {
        keyboard_requested = true;
        return;
    }
    SDL_TextInputType type = SDL_TEXTINPUT_TYPE_TEXT;
    if (mode == 1) type = SDL_TEXTINPUT_TYPE_TEXT_PASSWORD_HIDDEN;
    if (mode == 2) type = SDL_TEXTINPUT_TYPE_NUMBER;
    if (mode == 3) type = SDL_TEXTINPUT_TYPE_TEXT_EMAIL;
    SDL_PropertiesID props = SDL_CreateProperties();
    if (!props) return;
    SDL_SetNumberProperty(props, SDL_PROP_TEXTINPUT_TYPE_NUMBER, type);
    SDL_SetBooleanProperty(props, SDL_PROP_TEXTINPUT_MULTILINE_BOOLEAN, mode == 4);
    if (mode >= 1 && mode <= 3) SDL_SetBooleanProperty(props, SDL_PROP_TEXTINPUT_AUTOCORRECT_BOOLEAN, false);
    keyboard_requested = SDL_StartTextInputWithProperties(window, props);
    SDL_DestroyProperties(props);
}

static int emit(const char *event) {
    kind = event;
    return 6;
}

static void request_keyboard(void) {
#ifdef __ANDROID__
    // Some IMEs dismiss without ending SDL's text session.
    if (!visible_bottom && keyboard_requested) {
        keyboard_requested = false;
        if (SDL_TextInputActive(window)) SDL_StopTextInput(window);
    }
#endif
}

static int press(void) {
    request_keyboard();
    return emit(capture == FINGER ? "touch-down" : "down");
}

static int key(const SDL_KeyboardEvent *e) {
    shifted = (e->mod & SDL_KMOD_SHIFT) != 0;
#ifdef MOI_MACOS
    if ((e->mod & SDL_KMOD_GUI) && !(e->mod & SDL_KMOD_ALT)) {
        if (e->key == SDLK_LEFT) return emit("home");
        if (e->key == SDLK_RIGHT) return emit("end");
#else
    if ((e->mod & SDL_KMOD_CTRL) && !(e->mod & SDL_KMOD_ALT)) {
#endif
        switch (e->key) {
        case SDLK_A: return emit("select-all");
        case SDLK_X: return emit("cut");
        case SDLK_C: return emit("copy");
        case SDLK_V: return emit("paste");
        case SDLK_Z: return emit(shifted ? "redo" : "undo");
        case SDLK_Y: return emit("redo");
        case SDLK_HOME: return emit("document-start");
        case SDLK_END: return emit("document-end");
        case SDLK_RETURN: case SDLK_KP_ENTER: return emit("submit");
        }
    }
    if (e->repeat && e->key != SDLK_BACKSPACE && e->key != SDLK_DELETE &&
        e->key != SDLK_LEFT && e->key != SDLK_RIGHT &&
        e->key != SDLK_UP && e->key != SDLK_DOWN &&
        e->key != SDLK_PAGEUP && e->key != SDLK_PAGEDOWN) return 0;
    switch (e->key) {
    case SDLK_TAB:
        request_keyboard();
        return emit((e->mod & SDL_KMOD_SHIFT) ? "backtab" : "tab");
    case SDLK_RETURN: case SDLK_KP_ENTER: return emit("enter");
    case SDLK_SPACE: return emit("space");
    case SDLK_BACKSPACE: return emit("backspace");
    case SDLK_DELETE: return emit("delete");
    case SDLK_LEFT: return emit("left");
    case SDLK_RIGHT: return emit("right");
    case SDLK_UP: return emit("up-arrow");
    case SDLK_DOWN: return emit("down-arrow");
    case SDLK_PAGEUP: return emit("page-up");
    case SDLK_PAGEDOWN: return emit("page-down");
    case SDLK_HOME: return emit("home");
    case SDLK_END: return emit("end");
    case SDLK_ESCAPE: case SDLK_AC_BACK:
        return (handle_back || SDL_TextInputActive(window)) ? emit("escape") : 1;
    default: return 0; // Printable characters arrive through SDL_EVENT_TEXT_INPUT.
    }
}

// Code 6 is consumed only by the UI hook. -1 leaves common window events
// and the original canvas application's press-to-tap path to main.c.
int moi_ui_event(SDL_Event *event) {
    if (!enabled) return -1;
    input_timestamp = event->common.timestamp ? event->common.timestamp : SDL_GetTicksNS();
#ifdef __ANDROID__
    if (moi_preedit_event(event, &text, &edit_start, &edit_length)) return emit("compose");
#endif
    if (action_event && event->type == action_event + 1) {
#ifdef __ANDROID__
        SDL_LockSpinlock(&inset_lock);
        bool rescale = insets[DENSITY_DPI] != pending[DENSITY_DPI];
        bool changed = SDL_memcmp(insets, pending, sizeof(insets)) != 0;
        if (changed) SDL_memcpy(insets, pending, sizeof(insets));
        SDL_UnlockSpinlock(&inset_lock);
        if (!changed) return 0;
        if (rescale) moi_canvas_resize();
        visible_bottom = insets[0];
        ++inset_revision;
#endif
        return 5;
    }
    if (action_event && event->type == action_event + 5) {
        AccessEdit next = {0};
        SDL_LockSpinlock(&edits_lock);
        for (size_t i = 0; i < SDL_arraysize(edits); ++i) {
            if (edits[i].value && edits[i].ticket == (Uint32)event->user.code) {
                next = edits[i];
                edits[i].value = NULL;
                break;
            }
        }
        SDL_UnlockSpinlock(&edits_lock);
        if (!next.value) return 1;
        target = next.id;
        SDL_free(text);
        text = next.value;
        edit_start = next.start;
        edit_length = next.end - next.start;
        return emit(next.start < 0 ? "set-text" : "set-selection");
    }
    if (action_event && (event->type == action_event + 3 || event->type == action_event + 4)) {
        float value;
        SDL_memcpy(&value, &event->user.data1, sizeof(value));
        progress = value;
        target = event->user.code;
        return emit(event->type == action_event + 3 ? "set-progress" : "scroll-percent");
    }
    if (action_event && event->type == action_event + 2) {
        target = SDL_abs(event->user.code);
        return emit(event->user.code > 0 ? "page-forward" : "page-backward");
    }
    if (action_event && event->type == action_event) {
        request_keyboard();
        target = SDL_abs(event->user.code);
        return emit(event->user.code > 0 ? "activate" : "focus");
    }
    switch (event->type) {
    case SDL_EVENT_WINDOW_FOCUS_LOST:
        capture = NONE;
        return emit("blur");
    case SDL_EVENT_WINDOW_MOUSE_LEAVE:
        px = py = -1;
        return emit("hover");
    case SDL_EVENT_KEY_DOWN:
        return key(&event->key);
    case SDL_EVENT_TEXT_INPUT:
    case SDL_EVENT_TEXT_EDITING: {
        bool editing = event->type == SDL_EVENT_TEXT_EDITING;
        if (editing) {
            edit_start = event->edit.start;
            edit_length = event->edit.length;
        }
        const char *value = editing ? event->edit.text : event->text.text;
        SDL_free(text);
        text = SDL_strdup(value ? value : "");
        return emit(editing ? "compose" : "text");
    }
    case SDL_EVENT_MOUSE_WHEEL: {
        const SDL_MouseWheelEvent *w = &event->wheel;
        if ((!w->x && !w->y) ||
            !SDL_RenderCoordinatesFromWindow(renderer, w->mouse_x, w->mouse_y, &px, &py)) return 0;
        float direction = w->direction == SDL_MOUSEWHEEL_FLIPPED ? -1.0f : 1.0f;
        wheel_x = w->x * direction;
        wheel_y = w->y * direction;
        return emit("wheel");
    }
    case SDL_EVENT_MOUSE_BUTTON_DOWN:
    case SDL_EVENT_MOUSE_BUTTON_UP: {
        bool down = event->type == SDL_EVENT_MOUSE_BUTTON_DOWN;
        if (event->button.which == SDL_TOUCH_MOUSEID || event->button.button != SDL_BUTTON_LEFT ||
            capture != (down ? NONE : MOUSE)) return 0;
        if (!SDL_ConvertEventToRenderCoordinates(renderer, event)) return 0;
        px = event->button.x;
        py = event->button.y;
        capture = down ? MOUSE : NONE;
        return down ? press() : emit("up");
    }
    case SDL_EVENT_MOUSE_MOTION:
        if (event->motion.which == SDL_TOUCH_MOUSEID || capture == FINGER ||
            !SDL_ConvertEventToRenderCoordinates(renderer, event)) return 0;
        px = event->motion.x;
        py = event->motion.y;
        return emit(capture == MOUSE ? "move" : "hover");
    case SDL_EVENT_FINGER_DOWN:
    case SDL_EVENT_FINGER_UP:
    case SDL_EVENT_FINGER_CANCELED:
    case SDL_EVENT_FINGER_MOTION: {
        SDL_TouchFingerEvent *f = &event->tfinger;
        bool down = event->type == SDL_EVENT_FINGER_DOWN;
        if (f->touchID == SDL_MOUSE_TOUCHID || (down ? capture != NONE :
            capture != FINGER || finger != f->fingerID || touch != f->touchID)) return 0;
        if (event->type == SDL_EVENT_FINGER_CANCELED) {
            capture = NONE;
            return emit("cancel");
        }
        int w, h;
        if (!SDL_GetWindowSize(window, &w, &h) ||
            !SDL_RenderCoordinatesFromWindow(renderer, f->x*w, f->y*h, &px, &py)) return 0;
        if (down) {
            capture = FINGER;
            finger = f->fingerID;
            touch = f->touchID;
            return press();
        }
        if (event->type == SDL_EVENT_FINGER_MOTION) return emit("move");
        capture = NONE;
        return emit("up");
    }
    default: return -1;
    }
}

// Scrolls and slider previews use absolute positions. Catch up to the latest
// consecutive sample before drawing, without crossing a release, another
// finger, or a non-motion event. Other gestures still see the full path.
static void moi_ui_latest_drag(void) {
    SDL_Event batch[32];
    int count = SDL_PeepEvents(batch, SDL_arraysize(batch), SDL_PEEKEVENT,
                               SDL_EVENT_FIRST, SDL_EVENT_LAST);
    int n = 0;
    while (n < count) {
        const SDL_Event *e = &batch[n];
        if (capture == FINGER && e->type == SDL_EVENT_FINGER_MOTION &&
            e->tfinger.touchID == touch && e->tfinger.fingerID == finger) ++n;
        else if (capture == MOUSE && e->type == SDL_EVENT_MOUSE_MOTION &&
                 e->motion.which != SDL_TOUCH_MOUSEID && e->motion.windowID == SDL_GetWindowID(window)) ++n;
        else break;
    }
    if (n) {
        Uint32 type = batch[0].type;
        int taken = SDL_PeepEvents(batch, n, SDL_GETEVENT, type, type);
        if (taken > 0) moi_ui_event(&batch[taken - 1]);
    }
}

void moi_ui_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_ui_back);
    BIND(moi_ui_bars);
    BIND(moi_ui_reduced); BIND(moi_ui_interval);
    BIND(moi_ui_progress); BIND(moi_ui_target); BIND(moi_ui_item); BIND(moi_ui_publish);
    BIND(moi_inset_revision);
    BIND(moi_ui_enable); BIND(moi_ui_kind); BIND(moi_ui_text);
    BIND(moi_ui_edit_start); BIND(moi_ui_edit_length); BIND(moi_ui_clear_composition);
    BIND(moi_ui_wheel_x); BIND(moi_ui_wheel_y);
    BIND(moi_ui_input_seconds); BIND(moi_ui_latest_drag);
    BIND(moi_ui_shift); BIND(moi_ui_x); BIND(moi_ui_y); BIND(moi_ui_keyboard);
#undef BIND
}
