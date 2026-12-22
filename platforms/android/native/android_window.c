#include "android_window.h"
#include "bridge.h"
#include "input/ui.h"
#include <sys/system_properties.h>

bool moi_android_emulator(void) {
    char value[PROP_VALUE_MAX];
    return __system_property_get("ro.kernel.qemu", value) > 0 && !SDL_strcmp(value, "1");
}

static bool call_activity(const char *method, int value) {
    JNIEnv *env = moi_jni_begin(4);
    if (!env) return false;
    jobject activity = SDL_GetAndroidActivity();
    jmethodID apply = moi_jni_method(env, activity, method, "(I)V");
    if (apply) (*env)->CallVoidMethod(env, activity, apply, (jint)value);
    return moi_jni_end(env) && apply;
}

bool moi_android_orientation(int mode) { return call_activity("requestOrientation", mode); }
bool moi_android_system_bars(int appearance) { return call_activity("systemBars", appearance); }

// The Java UI thread publishes whole snapshots. Only the SDL thread
// touches live coordinates, density and renderer state.
static SDL_SpinLock lock;
static Uint32 back_event;
static int back_token;

// Each ownership interval gets a fresh token. Check both ends of the
// queue so a late callback cannot navigate a newly opened screen.
void moi_android_watch_back(Uint32 event_type) {
    SDL_LockSpinlock(&lock);
    back_event = event_type;
    back_token = back_token == SDL_MAX_SINT32 ? 1 : back_token + 1;
    int token = event_type ? back_token : 0;
    SDL_UnlockSpinlock(&lock);
    if (!call_activity("setBackToken", token)) SDL_Log("moi: cannot update Android Back registration");
}

JNIEXPORT void JNICALL Java_org_moi_scheme_MoiActivity_commitBack(
    JNIEnv *env, jclass cls, jint token) {
    (void)env;
    (void)cls;
    SDL_Event event;
    SDL_zero(event);
    SDL_LockSpinlock(&lock);
    if (token == back_token) event.type = back_event;
    SDL_UnlockSpinlock(&lock);
    event.user.code = token;
    if (event.type) SDL_PushEvent(&event);
}

bool moi_android_current_back(const SDL_UserEvent *event) {
    // Only the SDL thread writes these values.
    return event->type == back_event && event->code == back_token;
}

static Uint32 inset_event;
static jint pending[MOI_INSET_COUNT];
_Static_assert(sizeof(int) == sizeof(jint), "inset width");

void moi_android_watch_insets(Uint32 event_type) {
    SDL_LockSpinlock(&lock);
    inset_event = event_type;
    SDL_UnlockSpinlock(&lock);
}

void moi_android_read_insets(int *edges) {
    SDL_LockSpinlock(&lock);
    SDL_memcpy(edges, pending, sizeof(pending));
    SDL_UnlockSpinlock(&lock);
}

JNIEXPORT jboolean JNICALL Java_org_moi_scheme_MoiActivity_windowInsets(
    JNIEnv *env, jclass cls, jintArray edges) {
    (void)cls;
    if (!edges || (*env)->GetArrayLength(env, edges) != MOI_INSET_COUNT) return JNI_FALSE;
    jint next[MOI_INSET_COUNT];
    (*env)->GetIntArrayRegion(env, edges, 0, MOI_INSET_COUNT, next);
    if ((*env)->ExceptionCheck(env)) return JNI_FALSE;
    SDL_Event e;
    SDL_zero(e);
    SDL_LockSpinlock(&lock);
    e.type = inset_event;
    if (e.type) SDL_memcpy(pending, next, sizeof(next));
    SDL_UnlockSpinlock(&lock);
    return e.type && SDL_PushEvent(&e) ? JNI_TRUE : JNI_FALSE;
}
