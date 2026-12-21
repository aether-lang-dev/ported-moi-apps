#pragma once
#include <SDL3/SDL.h>

// Development builds only. Return zero when the host cannot sample.
Uint64 moi_peak_memory_kib(void);
