#include "services/documents/documents.h"
#include "bridge.h"

MoiDocumentReply *moi_document_request(int op, const char *value, const void *input, int n) {
    JNIEnv *env = moi_jni_begin(12);
    if (!env) return NULL;
    MoiDocumentReply *r = NULL;
    jobject activity = SDL_GetAndroidActivity();
    jmethodID method = moi_jni_method(env, activity, "documentRequest", "(I[B[BI)[B");
    jbyteArray path = method ? moi_jni_bytes(env, value, SDL_strlen(value)) : NULL;
    jbyteArray data = NULL;
    if (!path) goto done;
    if (op == MOI_DOC_WRITE_DOCUMENT) {
        data = moi_jni_bytes(env, input, n);
        if (!data) goto done;
    }
    jbyteArray result = (*env)->CallObjectMethod(env, activity, method, op, path, data, n);
    if (result && !(*env)->ExceptionCheck(env)) {
        int length = (*env)->GetArrayLength(env, result);
        r = moi_document_allocate(length);
        if (r && length) (*env)->GetByteArrayRegion(env, result, 0, length, (jbyte *)r->bytes);
    }
done:
    if (!moi_jni_end(env)) { SDL_free(r); return NULL; }
    return r;
}

// The activity owns pending Android picker requests.
void moi_documents_shutdown(void) {}
