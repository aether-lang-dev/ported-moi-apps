#include "services/documents/documents.h"
#include "windowing/windows.h"

enum { MAX_LIST = 4 * 1024 * 1024 };

// The callback can run before SDL_Show* returns or on a different thread.
// Keep the filter and suggested filename alive until it has completed.
typedef struct {
    char *value;
    SDL_DialogFileFilter filters[2];
    bool folder;
} Dialog;
static SDL_SpinLock lock;
static Dialog *pending;
static MoiDocumentReply *completed;

static MoiDocumentReply *selected_files(const char *const *files, bool folder) {
    if (!files) return moi_document_answer("E");
    if (!*files) return moi_document_answer("C");
    size_t length = 0;
    for (int i = 0; files[i]; ++i) {
        size_t n = SDL_strlen(files[i]);
        if (!n || n + 2 > MAX_LIST - length) return moi_document_answer("E");
        length += n + 2;
    }
    MoiDocumentReply *r = moi_document_allocate((int)length);
    if (!r) return NULL;
    unsigned char *p = r->bytes;
    for (int i = 0; files[i]; ++i) {
        size_t n = SDL_strlen(files[i]) + 1;
        *p++ = folder ? 'D' : 'F';
        SDL_memcpy(p, files[i], n);
        p += n;
    }
    return r;
}
static void SDLCALL chosen(void *context, const char *const *files, int filter) {
    (void)filter;
    Dialog *d = context;
    MoiDocumentReply *r = selected_files(files, d->folder);
    SDL_LockSpinlock(&lock);
    if (pending == d) {
        pending = NULL;
        completed = r;
        r = NULL;
    }
    SDL_UnlockSpinlock(&lock);
    SDL_free(r);
    SDL_free(d->value);
    SDL_free(d);
}
static MoiDocumentReply *dialog(int op, const char *value) {
    if (op == MOI_DOC_SELECTION) {
        SDL_LockSpinlock(&lock);
        MoiDocumentReply *r = completed;
        completed = NULL;
        SDL_UnlockSpinlock(&lock);
        return r;
    }
    Dialog *d = SDL_calloc(1, sizeof(*d));
    if (!d || !(d->value = SDL_strdup(value))) { SDL_free(d); return NULL; }
    d->folder = op == MOI_DOC_PICK_FOLDER;
    SDL_LockSpinlock(&lock);
    bool busy = pending || completed;
    if (!busy) pending = d;
    SDL_UnlockSpinlock(&lock);
    if (busy) {
        SDL_free(d->value);
        SDL_free(d);
        return NULL;
    }
    SDL_Window *parent = moi_primary_window();
    if (op == MOI_DOC_PICK_FOLDER) SDL_ShowOpenFolderDialog(chosen, d, parent, NULL, false);
    else if (op == MOI_DOC_SAVE_ONE) SDL_ShowSaveFileDialog(chosen, d, parent, NULL, 0, d->value);
    else {
        d->filters[0] = (SDL_DialogFileFilter){"Matching files", d->value};
        d->filters[1] = (SDL_DialogFileFilter){"All files", "*"};
        SDL_ShowOpenFileDialog(chosen, d, parent, *value ? d->filters : NULL,
                               *value ? 2 : 0, NULL, op == MOI_DOC_OPEN_MANY);
    }
    return moi_document_answer("Y");
}

MoiDocumentReply *moi_document_request(int op, const char *value, const void *input, int n) {
    (void)input;
    if (op <= MOI_DOC_SELECTION) return dialog(op, value);
    if (SDL_strncmp(value, "content://", 10) == 0) return NULL;
    if (op == MOI_DOC_DIRECTORY) {
        static const SDL_Folder folders[] = {
            SDL_FOLDER_HOME, SDL_FOLDER_DESKTOP, SDL_FOLDER_DOCUMENTS, SDL_FOLDER_DOWNLOADS,
            SDL_FOLDER_MUSIC, SDL_FOLDER_PICTURES, SDL_FOLDER_VIDEOS
        };
        return (size_t)n < SDL_arraysize(folders) ? moi_document_answer(SDL_GetUserFolder(folders[n])) : NULL;
    }
    return NULL;
}

void moi_documents_shutdown(void) {
    SDL_LockSpinlock(&lock);
    pending = NULL;  // A late platform callback owns its Dialog.
    MoiDocumentReply *r = completed;
    completed = NULL;
    SDL_UnlockSpinlock(&lock);
    SDL_free(r);
}
