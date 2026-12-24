// metadata.h -- what moi-metadata's native files include, for a build with
// no moi SDK. His metadata.h includes moi_plugin.h, and that SDL: all his
// macOS and Linux files take from either is bool and libc's string and stdio
// words, and the three entry points below, declared as he declares them. The
// provider table (MoiMetadataV1) and the plugin registration are moi's host's
// business and are not here.
//
// The three prototypes are from moi-metadata 0.5.0 (native/metadata.h),
// Copyright (c) 2026 Mohammadreza Hajianpour. Copyright (c) 2026 Paul Hammant.
// MIT: see LICENSE beside this file.
#pragma once
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// Input is a UTF-8 path of length bytes. Directory and tags return bytes
// written (up to capacity), NUL-ended fields one after another. Cover writes
// side*side*4 RGBA bytes and returns success. Zero denotes absence or
// failure. Safe on worker threads.
#ifdef __cplusplus
extern "C" {
#endif
int moi_player_directory(void *buffer, int length, int capacity, int versioned);
int moi_player_tags(void *buffer, int length, int capacity);
int moi_player_cover(void *buffer, int length, int side);
#ifdef __cplusplus
}
#endif
