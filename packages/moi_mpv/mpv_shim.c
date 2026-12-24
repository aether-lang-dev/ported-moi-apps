// mpv_shim.c -- the C under moi_mpv (module.ae): one mpv player, driven
// through libmpv's public client API, and its video as frames in memory
// through libmpv's render API with the software renderer.
//
// Written afresh from libmpv's public API alone: the headers mpv 0.42.0
// installs, mpv/client.h and mpv/render.h, and their comments. moi-mpv, the
// package this stands in for, is "All rights reserved"; its source was not
// read, and nothing here is translated from it.
//
// libmpv is not linked: it is looked for when first wanted (dlopen), so a
// program built with this starts on a machine with no mpv, where every call
// here gives 0, false or "" and moimpv_c_why() says what to install. Nor are
// its headers needed to compile this: the few types and numbers used are
// declared below, each beside the name of the header it is from.
//
// The library is looked for at, in turn: $MOI_MPV_LIB (with MOI_MPV_ONLY=1,
// there and nowhere else); MOI_MPV_LIBDIR, a directory given when this is
// compiled (-DMOI_MPV_LIBDIR=$(pkg-config --variable=libdir mpv), bare or in
// quotes);
// the loader's own search path; and the usual directories.
//
// All of it is for one thread, the one that calls it: the program's own.
// The one thing libmpv calls from another is frame_wake, which sets a flag.
//
// The names are moimpv_c_*, since an Aether module's own functions are
// moi_mpv_* in the C the compiler writes.
//
// Copyright (c) 2026 Paul Hammant.
// MIT: see LICENSE at the root of this tree.

#include <dlfcn.h>
#include <locale.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// ---- from mpv/client.h ----------------------------------------------------

typedef struct mpv_handle mpv_handle;

// enum mpv_format
enum { MPV_FORMAT_FLAG = 3, MPV_FORMAT_INT64 = 4, MPV_FORMAT_DOUBLE = 5 };

// enum mpv_event_id
enum {
    MPV_EVENT_NONE = 0,
    MPV_EVENT_SHUTDOWN = 1,
    MPV_EVENT_START_FILE = 6,
    MPV_EVENT_END_FILE = 7,
    MPV_EVENT_FILE_LOADED = 8
};

// enum mpv_end_file_reason
enum { MPV_END_FILE_REASON_ERROR = 4 };

// struct mpv_event; event_id is an enum mpv_event_id
typedef struct mpv_event {
    int event_id;
    int error;
    uint64_t reply_userdata;
    void *data;
} mpv_event;

// struct mpv_event_end_file, as far as it is read here: its first two
// members; reason is an enum mpv_end_file_reason
typedef struct mpv_event_end_file {
    int reason;
    int error;
} mpv_event_end_file;

// ---- from mpv/render.h ----------------------------------------------------

typedef struct mpv_render_context mpv_render_context;

// enum mpv_render_param_type
enum {
    MPV_RENDER_PARAM_INVALID = 0,
    MPV_RENDER_PARAM_API_TYPE = 1,
    MPV_RENDER_PARAM_SW_SIZE = 17,
    MPV_RENDER_PARAM_SW_FORMAT = 18,
    MPV_RENDER_PARAM_SW_STRIDE = 19,
    MPV_RENDER_PARAM_SW_POINTER = 20
};

// struct mpv_render_param; type is an enum mpv_render_param_type
typedef struct mpv_render_param {
    int type;
    void *data;
} mpv_render_param;

#define MPV_RENDER_API_TYPE_SW "sw"
#define MPV_RENDER_UPDATE_FRAME 1 // enum mpv_render_update_flag

// ---- the functions of libmpv that are used, found by name -----------------

static struct {
    // mpv/client.h
    mpv_handle *(*create)(void);
    int (*initialize)(mpv_handle *);
    void (*terminate_destroy)(mpv_handle *);
    const char *(*error_string)(int);
    void (*free)(void *);
    int (*set_option_string)(mpv_handle *, const char *, const char *);
    int (*command)(mpv_handle *, const char **);
    int (*set_property)(mpv_handle *, const char *, int, void *);
    int (*set_property_string)(mpv_handle *, const char *, const char *);
    int (*get_property)(mpv_handle *, const char *, int, void *);
    char *(*get_property_string)(mpv_handle *, const char *);
    mpv_event *(*wait_event)(mpv_handle *, double);
    // mpv/render.h
    int (*render_context_create)(mpv_render_context **, mpv_handle *, mpv_render_param *);
    void (*render_context_set_update_callback)(mpv_render_context *, void (*)(void *), void *);
    uint64_t (*render_context_update)(mpv_render_context *);
    int (*render_context_render)(mpv_render_context *, mpv_render_param *);
    void (*render_context_free)(mpv_render_context *);
} mpv;

static void *library = NULL;
static int looked = 0;
static char reason[512] = "";

#ifdef __APPLE__
static const char *const names[] = { "libmpv.2.dylib", "libmpv.dylib", NULL };
#else
static const char *const names[] = { "libmpv.so.2", "libmpv.so", NULL };
#endif

static void *find_in(const char *dir) {
    char path[1024];
    for (int i = 0; names[i]; i++) {
        if (dir) snprintf(path, sizeof path, "%s/%s", dir, names[i]);
        else snprintf(path, sizeof path, "%s", names[i]);
        void *h = dlopen(path, RTLD_NOW | RTLD_LOCAL);
        if (h) return h;
    }
    return NULL;
}

#define MOI_MPV_TEXT_(x) #x
#define MOI_MPV_TEXT(x) MOI_MPV_TEXT_(x)

static void *find_library(void) {
    const char *given = getenv("MOI_MPV_LIB");
    const char *only = getenv("MOI_MPV_ONLY");
    if (given && *given) {
        void *h = dlopen(given, RTLD_NOW | RTLD_LOCAL);
        if (h) return h;
    }
    if (only && strcmp(only, "1") == 0) return NULL;
#ifdef MOI_MPV_LIBDIR
    {
        // given bare or in quotes: -DMOI_MPV_LIBDIR=/usr/lib, or ="\"/usr/lib\""
        static char dir[1024];
        const char *given_dir = MOI_MPV_TEXT(MOI_MPV_LIBDIR);
        size_t n = strlen(given_dir);
        if (n >= 2 && given_dir[0] == '"' && given_dir[n - 1] == '"') { given_dir++; n -= 2; }
        if (n > 0 && n < sizeof dir) {
            memcpy(dir, given_dir, n);
            dir[n] = 0;
            void *h = find_in(dir);
            if (h) return h;
        }
    }
#endif
    { void *h = find_in(NULL); if (h) return h; }
    static const char *const dirs[] = {
        "/opt/homebrew/lib", "/usr/local/lib", "/usr/lib", "/usr/lib/x86_64-linux-gnu", NULL };
    for (int i = 0; dirs[i]; i++) { void *h = find_in(dirs[i]); if (h) return h; }
    return NULL;
}

#define FIND(member, symbol) \
    do { \
        *(void **)&mpv.member = dlsym(library, symbol); \
        if (!mpv.member && !missing) missing = symbol; \
    } while (0)

static int ready(void) {
    if (looked) return library != NULL;
    looked = 1;
    library = find_library();
    if (!library) {
        snprintf(reason, sizeof reason,
                 "libmpv was not found: install mpv (brew install mpv / apt install libmpv2), "
                 "or set MOI_MPV_LIB to the library");
        return 0;
    }
    const char *missing = NULL;
    FIND(create, "mpv_create");
    FIND(initialize, "mpv_initialize");
    FIND(terminate_destroy, "mpv_terminate_destroy");
    FIND(error_string, "mpv_error_string");
    FIND(free, "mpv_free");
    FIND(set_option_string, "mpv_set_option_string");
    FIND(command, "mpv_command");
    FIND(set_property, "mpv_set_property");
    FIND(set_property_string, "mpv_set_property_string");
    FIND(get_property, "mpv_get_property");
    FIND(get_property_string, "mpv_get_property_string");
    FIND(wait_event, "mpv_wait_event");
    FIND(render_context_create, "mpv_render_context_create");
    FIND(render_context_set_update_callback, "mpv_render_context_set_update_callback");
    FIND(render_context_update, "mpv_render_context_update");
    FIND(render_context_render, "mpv_render_context_render");
    FIND(render_context_free, "mpv_render_context_free");
    if (missing) {
        snprintf(reason, sizeof reason,
                 "the libmpv that was found is not one this can use: it has no %s", missing);
        dlclose(library);
        library = NULL;
        return 0;
    }
    return 1;
}

int moimpv_c_available(void) { return ready(); }

// Why there is no player: no library, or what libmpv said when it was asked
// for one. "" when there is nothing to say.
const char *moimpv_c_why(void) { ready(); return reason; }

// ---- the one player --------------------------------------------------------

enum { EMPTY = 0, LOADING = 1, PAUSED = 2, PLAYING = 3, ENDED = 4, FAILED = 5 };

static mpv_handle *player = NULL;
static mpv_render_context *render = NULL;
static int quiet_now = 0;
static int frames_wanted = 0;
static int phase = EMPTY;       // EMPTY, LOADING, FAILED, or PAUSED for "a file is loaded"
static atomic_int woken;        // libmpv has said there is something new to draw
static int fresh = 0;           // and it was a frame, not yet taken
static int have_frame = 0;      // a frame of this file has been there to draw
static unsigned char *surface = NULL;   // what libmpv draws into: rows 64 bytes apart or a multiple
static unsigned char *pixels = NULL;    // what frame() gives: w * h * 4, RGBA
static size_t surface_size = 0, pixels_size = 0;

static void failed(const char *what, int error) {
    snprintf(reason, sizeof reason, "%s: %s", what, mpv.error_string(error));
}

static void frame_wake(void *unused) { (void)unused; atomic_store(&woken, 1); }

static int start_frames(void) {
    if (render) return 1;
    mpv_render_param params[] = {
        { MPV_RENDER_PARAM_API_TYPE, (void *)MPV_RENDER_API_TYPE_SW },
        { MPV_RENDER_PARAM_INVALID, NULL }
    };
    int err = mpv.render_context_create(&render, player, params);
    if (err < 0) { render = NULL; failed("no frames from libmpv", err); return 0; }
    atomic_store(&woken, 0);
    fresh = 0;
    have_frame = 0;
    mpv.render_context_set_update_callback(render, frame_wake, NULL);
    mpv.set_property_string(player, "vo", "libmpv");
    return 1;
}

static void stop_frames(void) {
    if (!render) return;
    mpv.render_context_set_update_callback(render, NULL, NULL);
    mpv.render_context_free(render);
    render = NULL;
    fresh = 0;
    have_frame = 0;
}

int moimpv_c_open(int quiet) {
    if (!ready()) return 0;
    if (player) return 1;
    const char *env = getenv("MOI_MPV_QUIET");
    if (env && strcmp(env, "1") == 0) quiet = 1;
    quiet_now = quiet;
    // client.h: libmpv needs LC_NUMERIC to be "C", and mpv_create fails otherwise
    setlocale(LC_NUMERIC, "C");
    player = mpv.create();
    if (!player) {
        snprintf(reason, sizeof reason, "libmpv gave no player (mpv_create)");
        return 0;
    }
    static const char *const options[][2] = {
        { "config", "no" }, { "terminal", "no" }, { "input-default-bindings", "no" },
        { "osc", "no" }, { "idle", "yes" }, { "keep-open", "yes" },
        { "audio-display", "no" }, { "pause", "yes" }, { "ytdl", "no" },
        { "load-scripts", "no" }, { "force-window", "no" }, { NULL, NULL } };
    for (int i = 0; options[i][0]; i++) mpv.set_option_string(player, options[i][0], options[i][1]);
    // never a window of mpv's own: frames through the render API, or nothing
    if (quiet) mpv.set_option_string(player, "ao", "null");
    mpv.set_option_string(player, "vo", (quiet && !frames_wanted) ? "null" : "libmpv");
    int err = mpv.initialize(player);
    if (err < 0) {
        failed("libmpv did not start (mpv_initialize)", err);
        mpv.terminate_destroy(player);
        player = NULL;
        return 0;
    }
    phase = EMPTY;
    reason[0] = 0;
    if (frames_wanted) start_frames();
    return 1;
}

void moimpv_c_close(void) {
    if (!player) return;
    const char *stop[] = { "stop", NULL };
    mpv.command(player, stop);
    stop_frames();      // render.h: before the player is destroyed
    mpv.terminate_destroy(player);
    player = NULL;
    phase = EMPTY;
    frames_wanted = 0;
    free(surface); surface = NULL; surface_size = 0;
    free(pixels); pixels = NULL; pixels_size = 0;
}

static int flag(const char *name) {
    int v = 0;
    if (!player || mpv.get_property(player, name, MPV_FORMAT_FLAG, &v) < 0) return 0;
    return v != 0;
}
static int set_flag(const char *name, int on) {
    int v = on ? 1 : 0;
    return player && mpv.set_property(player, name, MPV_FORMAT_FLAG, &v) >= 0;
}
static double number(const char *name) {
    double v = 0;
    if (!player || mpv.get_property(player, name, MPV_FORMAT_DOUBLE, &v) < 0) return 0;
    return v;
}
static int set_number(const char *name, double v) {
    return player && mpv.set_property(player, name, MPV_FORMAT_DOUBLE, &v) >= 0;
}
static int whole(const char *name) {
    int64_t v = 0;
    if (!player || mpv.get_property(player, name, MPV_FORMAT_INT64, &v) < 0) return 0;
    return (int)v;
}

// A property as text, in a buffer of this file's that the next call of this
// writes over: the caller copies it (an Aether extern -> string does).
static char *text = NULL;
static size_t text_size = 0;
static const char *words(const char *name) {
    if (!player) return "";
    char *s = mpv.get_property_string(player, name);
    if (!s) return "";
    size_t n = strlen(s) + 1;
    if (n > text_size) {
        char *bigger = realloc(text, n);
        if (!bigger) { mpv.free(s); return ""; }
        text = bigger;
        text_size = n;
    }
    memcpy(text, s, n);
    mpv.free(s);
    return text;
}

// What libmpv has to say since last asked, none of it waited for
void moimpv_c_pump(void) {
    if (!player) return;
    for (;;) {
        mpv_event *e = mpv.wait_event(player, 0);
        if (!e || e->event_id == MPV_EVENT_NONE) break;
        if (e->event_id == MPV_EVENT_START_FILE) {
            phase = LOADING;
            fresh = 0;
            have_frame = 0;
        } else if (e->event_id == MPV_EVENT_FILE_LOADED) {
            phase = PAUSED;
        } else if (e->event_id == MPV_EVENT_END_FILE) {
            mpv_event_end_file *end = e->data;
            if (end && end->reason == MPV_END_FILE_REASON_ERROR) {
                phase = FAILED;
                failed("the file could not be played", end->error);
            } else {
                phase = EMPTY;
            }
        } else if (e->event_id == MPV_EVENT_SHUTDOWN) {
            phase = EMPTY;
        }
    }
}

// 0 empty, 1 loading, 2 paused, 3 playing, 4 ended, 5 failed. With keep-open
// a file that has played to its end stays loaded, and says eof-reached.
int moimpv_c_state(void) {
    if (!player) return EMPTY;
    moimpv_c_pump();
    if (phase != PAUSED) return phase;
    if (flag("eof-reached")) return ENDED;
    return flag("pause") ? PAUSED : PLAYING;
}

int moimpv_c_load(const char *path) {
    if (!player || !path) return 0;
    const char *args[] = { "loadfile", path, NULL };
    int err = mpv.command(player, args);
    if (err < 0) { failed("loadfile", err); return 0; }
    phase = LOADING;    // START_FILE says so too, a moment later
    return 1;
}

int moimpv_c_play(void) { return set_flag("pause", 0); }
int moimpv_c_pause(void) { return set_flag("pause", 1); }

int moimpv_c_seek(double seconds) {
    if (!player) return 0;
    char at[64];
    snprintf(at, sizeof at, "%.6f", seconds);
    for (char *c = at; *c; c++) if (*c == ',') *c = '.';
    const char *args[] = { "seek", at, "absolute+exact", NULL };
    return mpv.command(player, args) >= 0;
}

void moimpv_c_stop(void) {
    if (!player) return;
    const char *args[] = { "stop", NULL };
    mpv.command(player, args);
}

double moimpv_c_position(void) { return number("time-pos"); }
double moimpv_c_duration(void) { return number("duration"); }

int moimpv_c_video_width(void) {
    int w = whole("dwidth");
    return w > 0 ? w : whole("video-params/w");
}
int moimpv_c_video_height(void) {
    int h = whole("dheight");
    return h > 0 ? h : whole("video-params/h");
}

void moimpv_c_set_volume(double level) {
    if (level < 0) level = 0;
    if (level > 1) level = 1;
    set_number("volume", level * 100.0);
}
double moimpv_c_level(void) { return number("volume") / 100.0; }
void moimpv_c_set_muted(int on) { set_flag("mute", on); }
int moimpv_c_muted(void) { return flag("mute"); }
int moimpv_c_set_speed(double rate) { return rate > 0 && set_number("speed", rate); }
double moimpv_c_rate(void) { return player ? number("speed") : 0; }

const char *moimpv_c_meta(const char *key) {
    if (!player || !key || !*key) return "";
    char name[256];
    snprintf(name, sizeof name, "metadata/by-key/%s", key);
    return words(name);
}

// ---- tracks: the track-list property, a member at a time -------------------

int moimpv_c_track_count(void) { return whole("track-list/count"); }

static const char *of_track(int i, const char *member) {
    char name[64];
    if (i < 0) return "";
    snprintf(name, sizeof name, "track-list/%d/%s", i, member);
    return words(name);
}
const char *moimpv_c_track_kind(int i) { return of_track(i, "type"); }
int moimpv_c_track_id(int i) {
    char name[64];
    if (i < 0 || i >= moimpv_c_track_count()) return 0;
    snprintf(name, sizeof name, "track-list/%d/id", i);
    return whole(name);
}
const char *moimpv_c_track_title(int i) {
    const char *s = of_track(i, "title");
    if (*s) return s;
    return of_track(i, "lang");
}

// aid and sid are a number, or "no" or "auto": -1 for those
static int chosen(const char *name) {
    const char *s = words(name);
    if (*s < '0' || *s > '9') return -1;
    return atoi(s);
}
static int choose(const char *name, int id) {
    if (!player) return 0;
    char value[32];
    if (id < 0) snprintf(value, sizeof value, "no");
    else snprintf(value, sizeof value, "%d", id);
    return mpv.set_property_string(player, name, value) >= 0;
}
int moimpv_c_audio_track(void) { return chosen("aid"); }
int moimpv_c_subtitle_track(void) { return chosen("sid"); }
int moimpv_c_select_audio(int id) { return choose("aid", id); }
int moimpv_c_select_subtitle(int id) { return choose("sid", id); }

int moimpv_c_attach_subtitle(const char *path) {
    if (!player || !path) return 0;
    const char *args[] = { "sub-add", path, NULL };
    return mpv.command(player, args) >= 0;
}

// ---- keys ------------------------------------------------------------------

int moimpv_c_key(const char *name) {
    if (!player || !name || !*name) return 0;
    const char *args[] = { "keypress", name, NULL };
    return mpv.command(player, args) >= 0;
}

int moimpv_c_set_bindings(int on) {
    return player && mpv.set_property_string(player, "input-default-bindings", on ? "yes" : "no") >= 0;
}

// ---- frames ----------------------------------------------------------------

// Asked for before open, they are begun by it; after it, now. Before load
// either way, since a file's video goes to the vo there is when it starts.
int moimpv_c_frames(int on) {
    frames_wanted = on ? 1 : 0;
    if (!player) return on ? ready() : 1;
    if (on) return start_frames();
    stop_frames();
    if (quiet_now) mpv.set_property_string(player, "vo", "null");
    return 1;
}

static void look(void) {
    if (!render) return;
    if (atomic_exchange(&woken, 0)) {
        if (mpv.render_context_update(render) & MPV_RENDER_UPDATE_FRAME) {
            fresh = 1;
            have_frame = 1;
        }
    }
}

int moimpv_c_frame_fresh(void) { look(); return fresh; }

static void *aligned(size_t size) {
    void *p = NULL;
    if (posix_memalign(&p, 64, size) != 0) return NULL;
    return p;
}

// The frame there is now, scaled to w by h (libmpv keeps its shape, with
// black beside it), as w * h * 4 bytes of RGBA, every alpha 255. The bytes
// are this file's, and the next call's too. NULL when there is none.
void *moimpv_c_frame(int w, int h) {
    if (!render || w <= 0 || h <= 0 || w > 16384 || h > 16384) return NULL;
    look();
    if (!have_frame) return NULL;
    size_t stride = (((size_t)w * 4) + 63) & ~(size_t)63;
    size_t need = stride * (size_t)h;
    if (need > surface_size) {
        free(surface);
        surface = aligned(need);
        surface_size = surface ? need : 0;
    }
    size_t out = (size_t)w * 4 * (size_t)h;
    if (out > pixels_size) {
        free(pixels);
        pixels = malloc(out);
        pixels_size = pixels ? out : 0;
    }
    if (!surface || !pixels) return NULL;
    int size[2] = { w, h };
    mpv_render_param params[] = {
        { MPV_RENDER_PARAM_SW_SIZE, size },
        { MPV_RENDER_PARAM_SW_FORMAT, (void *)"rgb0" },
        { MPV_RENDER_PARAM_SW_STRIDE, &stride },
        { MPV_RENDER_PARAM_SW_POINTER, surface },
        { MPV_RENDER_PARAM_INVALID, NULL }
    };
    if (mpv.render_context_render(render, params) < 0) return NULL;
    fresh = 0;
    for (int y = 0; y < h; y++) {
        const unsigned char *from = surface + stride * (size_t)y;
        unsigned char *to = pixels + (size_t)w * 4 * (size_t)y;
        memcpy(to, from, (size_t)w * 4);
        for (int x = 0; x < w; x++) to[x * 4 + 3] = 255;
    }
    return pixels;
}

// For a check: a sum over a frame's bytes (FNV-1a, 32 bits, as a positive
// int), and whether any of it is other than black
int moimpv_c_pixels_sum(const void *data, int w, int h) {
    if (!data || w <= 0 || h <= 0) return 0;
    const unsigned char *p = data;
    size_t n = (size_t)w * 4 * (size_t)h;
    uint32_t sum = 2166136261u;
    for (size_t i = 0; i < n; i++) { sum ^= p[i]; sum *= 16777619u; }
    return (int)(sum & 0x7fffffff);
}
int moimpv_c_pixels_lit(const void *data, int w, int h) {
    if (!data || w <= 0 || h <= 0) return 0;
    const unsigned char *p = data;
    size_t n = (size_t)w * (size_t)h;
    for (size_t i = 0; i < n; i++)
        if (p[i * 4] > 16 || p[i * 4 + 1] > 16 || p[i * 4 + 2] > 16) return 1;
    return 0;
}

// ---- not libmpv: the OpenSubtitles hash of a file ---------------------------
//
// As it is publicly documented: the file's size, plus its first 64 KiB and
// its last 64 KiB each read as 8192 little-endian 64-bit numbers, all summed
// in 64 bits, written as 16 hex digits. "" for a file under 128 KiB, or one
// that cannot be read.

#define HASH_BLOCK 65536

static int add_block(FILE *f, uint64_t *sum) {
    unsigned char block[8];
    for (int i = 0; i < HASH_BLOCK / 8; i++) {
        if (fread(block, 1, 8, f) != 8) return 0;
        uint64_t v = 0;
        for (int b = 7; b >= 0; b--) v = (v << 8) | block[b];
        *sum += v;
    }
    return 1;
}

const char *moimpv_c_movie_hash(const char *path) {
    static char hex[17];
    hex[0] = 0;
    if (!path) return hex;
    FILE *f = fopen(path, "rb");
    if (!f) return hex;
    int ok = fseeko(f, 0, SEEK_END) == 0;
    off_t size = ok ? ftello(f) : -1;
    if (size >= 2 * HASH_BLOCK) {
        uint64_t sum = (uint64_t)size;
        ok = fseeko(f, 0, SEEK_SET) == 0 && add_block(f, &sum)
          && fseeko(f, size - HASH_BLOCK, SEEK_SET) == 0 && add_block(f, &sum);
        if (ok) snprintf(hex, sizeof hex, "%016llx", (unsigned long long)sum);
    }
    fclose(f);
    return hex;
}
