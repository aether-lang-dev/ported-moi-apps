#include "runtime/peak_memory.h"
#include <sys/resource.h>

Uint64 moi_peak_memory_kib(void) {
    struct rusage usage;
    if (getrusage(RUSAGE_SELF, &usage) != 0) return 0;
#ifdef MOI_MACOS
    return usage.ru_maxrss / 1024;
#else
    return usage.ru_maxrss;
#endif
}
