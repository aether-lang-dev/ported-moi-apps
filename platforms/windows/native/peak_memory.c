#include "runtime/peak_memory.h"
#include <windows.h>
#include <psapi.h>

Uint64 moi_peak_memory_kib(void) {
    PROCESS_MEMORY_COUNTERS counters = {0};
    if (GetProcessMemoryInfo(GetCurrentProcess(), &counters, sizeof(counters)))
        return counters.PeakWorkingSetSize / 1024;
    return 0;
}
