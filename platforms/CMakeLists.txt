cmake_minimum_required(VERSION 3.22)
project(moi LANGUAGES C)
set(CMAKE_C_STANDARD 11)
find_package(SDL3 REQUIRED CONFIG)
option(MOI_PRODUCTION "Build a project for distribution" OFF)

if(ANDROID)
    set(moi_platform android)
elseif(WIN32)
    set(moi_platform windows)
elseif(CMAKE_SYSTEM_NAME STREQUAL "Darwin")
    set(moi_platform macos)
elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux" AND CMAKE_SYSTEM_PROCESSOR STREQUAL "x86_64")
    set(moi_platform linux)
else()
    message(FATAL_ERROR "Supported targets are Android, Windows x64, Linux x64 and macOS")
endif()
set(host_dir "${CMAKE_CURRENT_SOURCE_DIR}/${moi_platform}")
set(shared "${CMAKE_CURRENT_SOURCE_DIR}/shared")
set(adapter "${host_dir}/native")
include("${host_dir}/host.cmake")
target_link_libraries(main PRIVATE SDL3::SDL3 chez)
# Every platform provides services, text shaping and accessibility. Compile
# the same runtime and drawing code for all four backends.
target_include_directories(main PRIVATE "${shared}/include")
target_sources(main PRIVATE
    shared/runtime/main.c shared/runtime/events.c shared/runtime/modules.c shared/runtime/platform.c
    shared/windowing/windows.c shared/windowing/menus.c shared/runtime/documents.c
    shared/input/ui.c shared/input/clipboard.c
    shared/rendering/canvas.c shared/rendering/geometry.c shared/rendering/media.c shared/rendering/gradient.c shared/rendering/effects.c)
include(shared/services/build.cmake)

# Only the SDK sources need the shared tree on their include path. Package
# sources added below use the public headers and their own dependencies.
get_target_property(host_sources main SOURCES)
set_property(SOURCE ${host_sources} APPEND PROPERTY INCLUDE_DIRECTORIES "${shared}" "${adapter}")
if(MOI_PLUGIN_DIR)
    include(shared/plugins/build.cmake)
endif()

set(MOI_RENDERER "default" CACHE STRING "Preferred SDL renderer")
if(NOT MOI_RENDERER MATCHES "^(default|gpu|software)$")
    message(FATAL_ERROR "Invalid MOI_RENDERER")
endif()
target_compile_definitions(main PRIVATE MOI_RENDERER="${MOI_RENDERER}")
include(shared/rendering/shaders/build.cmake)
option(MOI_RENDER_BENCHMARK "Compile the Daybreak test probe" OFF)
if(MOI_RENDER_BENCHMARK)
    target_compile_definitions(main PRIVATE MOI_RENDER_BENCHMARK)
    if(WIN32)
        target_link_libraries(main PRIVATE psapi)
    endif()
endif()

option(MOI_DEVELOPMENT "Link development host metrics" OFF)
if(MOI_DEVELOPMENT)
    target_compile_definitions(main PRIVATE MOI_DEVELOPMENT)
    if(WIN32)
        target_link_libraries(main PRIVATE psapi)
    endif()
endif()
