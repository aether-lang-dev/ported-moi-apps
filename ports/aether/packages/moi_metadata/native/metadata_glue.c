// metadata_glue.c -- moi_metadata's module.ae on moi-metadata's native entry
// points: what src/moi-metadata.sls does around them, in C. The path goes
// into a block big enough for the answer, the native function writes its
// NUL-ended fields over it, and the fields are handed out one at a time.
// A query is its own block, so two threads may each hold one.
//
// Copyright (c) 2026 Paul Hammant.
// MIT: see LICENSE at the root of this tree.
#include "metadata.h"

typedef struct { char *block; int size; int count; } MoiMetaFields;

static MoiMetaFields *fields_of(char *block, int size) {
    if (size <= 0) { free(block); return NULL; }
    MoiMetaFields *q = malloc(sizeof *q);
    if (!q) { free(block); return NULL; }
    q->block = block; q->size = size; q->count = 0;
    // As the Scheme splits it: a field ends at each NUL, and bytes after the
    // last NUL are no field
    for (int i = 0; i < size; ++i) if (!block[i]) q->count++;
    return q;
}

static char *block_for(const char *path, int capacity, int *length) {
    size_t n = strlen(path);
    if (n > 0x7fffffff) return NULL;
    size_t room = n > (size_t)capacity ? n : (size_t)capacity;
    char *block = malloc(room ? room : 1);
    if (!block) return NULL;
    memcpy(block, path, n);
    *length = (int)n;
    return block;
}

// The entries of a folder, three fields each or four when versioned, then one
// empty field: NULL when it cannot be read
void *moimeta_c_directory(const char *path, int versioned) {
    int n, capacity = 4194304;
    char *block = block_for(path, capacity, &n);
    if (!block) return NULL;
    return fields_of(block, moi_player_directory(block, n, capacity, versioned));
}

// Title, artist, album, milliseconds: NULL for what is no media file
void *moimeta_c_tags(const char *path) {
    int n, capacity = 16384;
    char *block = block_for(path, capacity, &n);
    if (!block) return NULL;
    return fields_of(block, moi_player_tags(block, n, capacity));
}

int moimeta_c_count(void *query) { return query ? ((MoiMetaFields *)query)->count : 0; }

// Field i, which is the block's own: copied where it is taken
const char *moimeta_c_field(void *query, int i) {
    MoiMetaFields *q = query;
    if (!q || i < 0 || i >= q->count) return "";
    const char *at = q->block;
    while (i-- > 0) at += strlen(at) + 1;
    return at;
}

void moimeta_c_free(void *query) {
    MoiMetaFields *q = query;
    if (q) { free(q->block); free(q); }
}

// side*side*4 bytes of RGBA into out, which has that much room: 0 when the
// file has no cover that can be read
int moimeta_c_cover(const char *path, int side, unsigned char *out) {
    int n, size = side * side * 4;
    char *block = block_for(path, size, &n);
    if (!block) return 0;
    int ok = moi_player_cover(block, n, side);
    if (ok) memcpy(out, block, (size_t)size);
    free(block);
    return ok != 0;
}

// A sum of bytes for a check to print: FNV-1a, 32 bits
unsigned int moimeta_c_sum(const unsigned char *data, int length) {
    unsigned int h = 2166136261u;
    for (int i = 0; i < length; ++i) { h ^= data[i]; h *= 16777619u; }
    return h;
}
