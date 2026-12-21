#include "moi_plugin.h"

// A package sees the public SDK, never the manager or its generated table.
#if __has_include("moi_plugin_v1.h")
#error Obsolete plugin header in the SDK
#endif
#if __has_include("plugins/plugin_manager.h") || __has_include("runtime/modules.h") || __has_include("plugins.inc") || \
    __has_include("services/camera/camera.h") || __has_include("windowing/windows.h")
#error Private moi headers leaked into the plugin include path
#endif

extern int add_two(int);
static void start(SDL_Window *window) {
    for (int i = 0; i < 10000; ++i) moi_plugin_request_redraw();
    if (window) moi_plugin_bind("test_plugin_answer", (void *)add_two);
}
const MoiPluginV2 moi_test_plugin_plugin = { .init = start };
