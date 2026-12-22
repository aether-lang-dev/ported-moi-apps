#pragma once
#include <SDL3/SDL.h>

bool moi_android_emulator(void);
bool moi_android_orientation(int mode);
bool moi_android_system_bars(int appearance);
void moi_android_watch_back(Uint32 event_type);
bool moi_android_current_back(const SDL_UserEvent *event);
void moi_android_watch_insets(Uint32 event_type);
void moi_android_read_insets(int *edges);
