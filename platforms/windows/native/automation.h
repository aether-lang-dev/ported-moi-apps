#pragma once
#include <windows.h>
#include <string>
#include <vector>
#include "accessibility/access.h"

namespace automation {
struct Control {
    int id, role, flags;
    SDL_Rect bounds;
    std::wstring name, value, description, error;
    int parent, start, end;
    double low, high, current, step;
};
void publish(HWND window, const std::vector<Control>& children);
void close();
LRESULT provider(HWND window, WPARAM wp, LPARAM lp);
bool edit(int id, const wchar_t *text, int length, int start = -1, int end = -1);
}
