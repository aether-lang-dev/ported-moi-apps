#pragma once
#include <SDL3/SDL.h>

// Private wire contract. The host tests compare every operation with
// (moi documents) and the Android Storage Access Framework adapter.
enum MoiDocumentOperation {
    MOI_DOC_OPEN_ONE = 1,
    MOI_DOC_OPEN_MANY = 2,
    MOI_DOC_SAVE_ONE = 3,
    MOI_DOC_PICK_FOLDER = 4,
    MOI_DOC_SELECTION = 5,
    MOI_DOC_DISPLAY_NAME = 6,
    MOI_DOC_READ_DOCUMENT = 7,
    MOI_DOC_WRITE_DOCUMENT = 8,
    MOI_DOC_RETAIN = 9,
    MOI_DOC_PERSISTED = 10,
    MOI_DOC_RELEASE_GRANT = 11,
    MOI_DOC_CHILDREN = 12,
    MOI_DOC_DIRECTORY = 13,
};

// Blocking calls own these buffers outside Chez. Transfer exactly one
// reply to the caller, or return NULL on failure.
typedef struct {
    int length;
    unsigned char bytes[];
} MoiDocumentReply;

MoiDocumentReply *moi_document_allocate(int length);
MoiDocumentReply *moi_document_answer(const char *text);
MoiDocumentReply *moi_document_request(int op, const char *value, const void *input, int n);
void moi_documents_register(void);
void moi_documents_shutdown(void);
