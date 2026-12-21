// Development host only. Keep the monotonic startup clock independent of
// SDL initialization and sample resident memory only on an explicit request.
#include "runtime/peak_memory.h"

static Uint64 trace_start, trace_rate, trace_heap;
static void trace_begin(void) {
    trace_start = SDL_GetPerformanceCounter();
    trace_rate = SDL_GetPerformanceFrequency();
    trace_heap = 0;
}
static Uint64 moi_trace(int field) {
    if (field == 0) {
        Uint64 ticks = SDL_GetPerformanceCounter() - trace_start;
        return (ticks / trace_rate) * 1000000 + (ticks % trace_rate) * 1000000 / trace_rate;
    }
    if (field == 2) return trace_heap;
    return moi_peak_memory_kib();
}
