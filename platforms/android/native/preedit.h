#pragma once
#include <SDL3/SDL.h>

void moi_preedit_init(void);
void moi_preedit_close(void);
void moi_preedit_reset(int mode);
bool moi_preedit_event(SDL_Event *event, char **text, int *start, int *length);
