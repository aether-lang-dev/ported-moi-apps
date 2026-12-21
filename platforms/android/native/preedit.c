#include "preedit.h"
#include <jni.h>

// The Java thread owns the Editable. Only UTF-8 previews cross threads.
// An SDL event carries a sequence number, never a borrowed Java buffer.
// Limit retained previews even if the render thread stalls or shuts down.
typedef struct { char *bytes; int start, length; Uint32 ticket; } Preview;
static Preview slots[16];
static SDL_SpinLock lock;
static Uint32 event_type, sequence;

void moi_preedit_init(void) {
    Uint32 type = SDL_RegisterEvents(1);
    SDL_LockSpinlock(&lock);
    event_type = type;
    SDL_UnlockSpinlock(&lock);
}

static void discard(bool close) {
    SDL_LockSpinlock(&lock);
    if (close) event_type = 0;
    for (size_t i = 0; i < SDL_arraysize(slots); ++i) {
        SDL_free(slots[i].bytes);
        slots[i].bytes = NULL;
    }
    SDL_UnlockSpinlock(&lock);
}

void moi_preedit_close(void) { discard(true); }

void moi_preedit_reset(int mode) {
    discard(false);
    JNIEnv *env = SDL_GetAndroidJNIEnv();
    if (!env) return;
    jobject activity = SDL_GetAndroidActivity();
    if (!activity) return;
    jclass cls = (*env)->GetObjectClass(env, activity);
    jmethodID reset = cls ? (*env)->GetMethodID(env, cls, "resetComposition", "(I)V") : NULL;
    if (reset) (*env)->CallVoidMethod(env, activity, reset, (jint)mode);
    if (cls) (*env)->DeleteLocalRef(env, cls);
    (*env)->DeleteLocalRef(env, activity);
    if ((*env)->ExceptionCheck(env)) (*env)->ExceptionClear(env);
}

JNIEXPORT void JNICALL Java_org_libsdl_app_MoiEdit_editing(
        JNIEnv *env, jclass cls, jbyteArray utf8, jint start, jint length) {
    (void)cls;
    jsize n = (*env)->GetArrayLength(env, utf8);
    if (n > 32768) return;
    char *bytes = SDL_malloc((size_t)n + 1);
    if (!bytes) return;
    (*env)->GetByteArrayRegion(env, utf8, 0, n, (jbyte *)bytes);
    if ((*env)->ExceptionCheck(env)) { SDL_free(bytes); return; }
    bytes[n] = 0;
    SDL_Event e;
    SDL_zero(e);
    SDL_LockSpinlock(&lock);
    e.type = event_type;
    if (event_type) {
        Uint32 ticket = ++sequence;
        Preview *slot = &slots[ticket % SDL_arraysize(slots)];
        SDL_free(slot->bytes);
        *slot = (Preview){bytes, start, length, ticket};
        e.user.code = (Sint32)ticket;
    }
    SDL_UnlockSpinlock(&lock);
    if (e.type) SDL_PushEvent(&e);
    else SDL_free(bytes);
}

bool moi_preedit_event(SDL_Event *e, char **text, int *start, int *length) {
    if (!event_type || e->type != event_type) return false;
    Uint32 ticket = (Uint32)e->user.code;
    Preview *slot = &slots[ticket % SDL_arraysize(slots)];
    SDL_LockSpinlock(&lock);
    bool found = slot->ticket == ticket && slot->bytes;
    if (found) {
        SDL_free(*text);
        *text = slot->bytes;
        slot->bytes = NULL;
        *start = slot->start;
        *length = slot->length;
    }
    SDL_UnlockSpinlock(&lock);
    return found;
}
