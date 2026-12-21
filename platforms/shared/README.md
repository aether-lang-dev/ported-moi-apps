# Shared native host

Use the [runtime walkthrough](../../docs/architecture.md) to follow a frame and the [capability matrix](../../docs/capabilities.md) to check which hosts implement a feature. Changes specific to one OS belong in [platforms](../). Standalone dependencies such as [sound effects](https://github.com/moi-meta/moi-sound) use the [plugin interface](../../docs/plugins.md).

The entry point is [runtime/main.c](runtime/main.c). [CMakeLists.txt](../CMakeLists.txt) selects the Chez kernel, SDL and one platform backend. Application state, navigation and product behavior belong in Scheme.

| Directory | Responsibility |
| --- | --- |
| [`include/`](include/) | Public C headers for package authors. Names start with `moi_`. |
| `runtime/` | Start Chez, coordinate SDL events and lifecycle, register foreign procedures and stop services. |
| `windowing/` | SDL windows, title bars and menus. |
| `rendering/` | Canvas, geometry, textures, fonts, effects and shaders. `media.c` owns image and text rendering. |
| `input/` | Window and control events, text input and clipboard snapshots. |
| `text/`, `accessibility/` | Shared contracts for shaping and accessibility. |
| [`../`](../) | One host per OS, including its service adapters. Shared SDL device support lives in `services/system.c`. |
| `services/` | Import-selected services. Shared code and contracts live here. CMake adds the selected host’s implementation when required. |
| [`plugins/`](plugins/) | Build the selected packages and dispatch callbacks through the internal [plugin manager](plugins/plugin_manager.c). |

[Document I/O](services/documents/documents.c) owns byte limits, reply lifetimes and local file streams. The [SDL picker](services/documents/sdl_documents.c) retains filter strings until its callback runs. [Android](../android/native/documents.c) forwards picker requests and content URIs to the activity. Keep the [operation numbers](services/documents/documents.h) aligned with the Scheme and Java constants. The host tests check each mapping.

[runtime/events.c](runtime/events.c) holds bounded queues for cold links and desktop or share callbacks. Links have priority. A sleeping host wakes on the first action and consumes the payload on its app thread after resume. Keep waits interruptible and remove the lifecycle watch before stopping the queues.

[services/build.cmake](services/build.cmake) groups each optional service with its dependencies. The CLI writes module selections from the program's imports. [runtime/modules.c](runtime/modules.c) owns registration, renderer changes, device removal, suspension and shutdown. Pause and live replacement close input devices and discard clipboard snapshots. Shutdown also releases the Android media session. Keep each cleanup safe to repeat. Keep decoders and other optional dependencies out of the default link. The development host may include extra modules for live edits.

[Native capabilities](../../docs/capabilities.md) describes the platform matrix and import checks. When adding an adapter, update the [catalog](../../scheme/moi/private/capabilities.sls), the build flags, the host identifiers and the release probes together.

[moi_plugin.h](include/moi_plugin.h) defines the ABI 2 lifecycle and named provider tables. Playback implementations live in external packages and share [moi_playback.h](include/moi_playback.h). Packages include these headers by name. Only headers in `include/` are public.

[plugin_manager.h](plugins/plugin_manager.h) declares how the runtime starts, calls and stops the selected plugins. Keep internal headers beside their implementations and name them for the work they do. The build gives the manager access to the generated plugin table and keeps the native source root off package include paths. See [native packages](../../docs/plugins.md) and [integration tests](../../docs/testing.md#integration-runner).

Keep OS headers and foreign callbacks in the host adapters. [Android window integration](../android/native/android_window.c) publishes complete inset snapshots across threads and handles system bars, orientation and emulator detection. Only the SDL thread updates the renderer. The [Win32 clipboard adapter](../windows/native/clipboard.c) handles HTML fragments. Linux and the Windows dummy driver use [SDL selections](input/selection.c). The development host samples peak memory through [a separate interface](runtime/peak_memory.h) that stays out of release builds.

Android service calls share [the JNI bridge](../android/native/bridge.h). Use one local reference frame per operation and the activity class loader for optional Java code. The media session caches its class on the application thread until shutdown. No JNI environment or activity is cached.
