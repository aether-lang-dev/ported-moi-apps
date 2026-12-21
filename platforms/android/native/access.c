#include "accessibility/access.h"
#include <jni.h>

JNIEXPORT jboolean JNICALL Java_org_moi_scheme_MoiActivity_controlAction(
    JNIEnv *env, jclass cls, jint id, jboolean activate) {
    (void)env;
    (void)cls;
    return id > 0 && moi_access_action(id, activate != JNI_FALSE);
}

JNIEXPORT jboolean JNICALL Java_org_moi_scheme_MoiActivity_editAction(
    JNIEnv *env, jclass cls, jint id, jbyteArray utf8, jint start, jint end) {
    (void)cls;
    if (!utf8) return false;
    jsize size = (*env)->GetArrayLength(env, utf8);
    if (size > 1048576) return false;
    char *text = SDL_malloc(size + 1);
    if (!text) return false;
    (*env)->GetByteArrayRegion(env, utf8, 0, size, (jbyte *)text);
    text[size] = 0;
    bool ok = !(*env)->ExceptionCheck(env) && SDL_strlen(text) == (size_t)size &&
              moi_access_edit(id, text, start, end);
    SDL_free(text);
    return ok;
}

static bool put(JNIEnv *env, jobjectArray array, int i, const char *s) {
    jchar *wide = (jchar *)SDL_iconv_string("UTF-16LE", "UTF-8", s, SDL_strlen(s)+1);
    if (!wide) return false;
    int len = 0;
    while (wide[len]) ++len;
    jstring value = (*env)->NewString(env, wide, len);
    SDL_free(wide);
    if (!value) return false;
    (*env)->SetObjectArrayElement(env, array, i, value);
    (*env)->DeleteLocalRef(env, value);
    return !(*env)->ExceptionCheck(env);
}

void moi_access_publish(SDL_Window *window, const MoiItem *items, int count) {
    (void)window;
    JNIEnv *env = (JNIEnv *)SDL_GetAndroidJNIEnv();
    if (!env) return;
    if ((*env)->PushLocalFrame(env, 10) < 0) { (*env)->ExceptionClear(env); return; }
    jobject app = SDL_GetAndroidActivity();
    jclass cls = app ? (*env)->GetObjectClass(env, app) : NULL;
    jmethodID send = cls ? (*env)->GetMethodID(env, cls, "publishControls", "([I[Ljava/lang/String;)V") : NULL;
    jclass string = send ? (*env)->FindClass(env, "java/lang/String") : NULL;
    jintArray data = string ? (*env)->NewIntArray(env, count*13) : NULL;
    jobjectArray labels = data ? (*env)->NewObjectArray(env, count*4, string, NULL) : NULL;
    if (labels) {
        for (int i = 0; i < count; ++i) {
            const MoiItem *n = items+i;
            SDL_Rect b = n->bounds;
            jint row[13] = {n->id, n->role, n->flags, b.x, b.y, b.x+b.w, b.y+b.h,
                            0, 0, 0, n->parent, n->start, n->end};
            SDL_memcpy(row+7, &n->minimum, sizeof(float));
            SDL_memcpy(row+8, &n->maximum, sizeof(float));
            SDL_memcpy(row+9, &n->current, sizeof(float));
            (*env)->SetIntArrayRegion(env, data, i*13, 13, row);
            if ((*env)->ExceptionCheck(env) || !put(env, labels, 4*i, n->name) ||
                !put(env, labels, 4*i+1, n->value) || !put(env, labels, 4*i+2, n->description) ||
                !put(env, labels, 4*i+3, n->error)) goto done;
        }
        (*env)->CallVoidMethod(env, app, send, data, labels);
    }
done:
    if ((*env)->ExceptionCheck(env)) {
        (*env)->ExceptionClear(env);
        SDL_LogWarn(SDL_LOG_CATEGORY_APPLICATION, "moi: accessibility snapshot unavailable");
    }
    (*env)->PopLocalFrame(env, NULL);
}

void moi_access_close(void) {
    // All Java references belong to the activity.
}
