#include <scheme.h>
#include "services/documents/documents.h"

enum { MAX_BYTES = 64 * 1024 * 1024 };

MoiDocumentReply *moi_document_allocate(int length) {
    if (length < 0 || length > MAX_BYTES) return NULL;
    MoiDocumentReply *r = SDL_malloc(sizeof(*r) + length);
    if (r) r->length = length;
    return r;
}
MoiDocumentReply *moi_document_answer(const char *text) {
    if (!text) return NULL;
    MoiDocumentReply *r = moi_document_allocate((int)SDL_strlen(text));
    if (r) SDL_memcpy(r->bytes, text, r->length);
    return r;
}
static int moi_document_length(MoiDocumentReply *r) { return r->length; }
static void moi_document_take(MoiDocumentReply *r, void *dest) {
    if (dest && r->length) SDL_memcpy(dest, r->bytes, r->length);
    SDL_free(r);
}

static MoiDocumentReply *moi_document_query(int op, const char *value, const void *data, int n) {
    if (!value || n < 0 || n > MAX_BYTES || op < MOI_DOC_OPEN_ONE || op > MOI_DOC_DIRECTORY)
        return NULL;
    if (op == MOI_DOC_WRITE_DOCUMENT && n && !data) return NULL;
    if ((op != MOI_DOC_READ_DOCUMENT && op != MOI_DOC_WRITE_DOCUMENT) || SDL_strncmp(value, "content://", 10) == 0)
        return moi_document_request(op, value, data, n);
    SDL_IOStream *file = SDL_IOFromFile(value, op == MOI_DOC_READ_DOCUMENT ? "rb" : "wb");
    if (!file) return NULL;
    MoiDocumentReply *result = NULL;
    if (op == MOI_DOC_READ_DOCUMENT) {
        Sint64 size = SDL_GetIOSize(file);
        if (size >= 0 && size <= n) result = moi_document_allocate((int)size);
        if (result && size && SDL_ReadIO(file, result->bytes, (size_t)size) != (size_t)size) {
            SDL_free(result);
            result = NULL;
        }
    } else if (!n || SDL_WriteIO(file, data, n) == (size_t)n) result = moi_document_answer("Y");
    if (!SDL_CloseIO(file)) { SDL_free(result); result = NULL; }
    return result;
}

void moi_documents_register(void) {
#define BIND(name) Sforeign_symbol(#name, (void *)name)
    BIND(moi_document_query); BIND(moi_document_length); BIND(moi_document_take);
    Sforeign_symbol("moi_document_copy", (void *)SDL_memcpy);
#undef BIND
}
