// From moi-metadata 0.5.0 (native/macos/metadata-macos.m), Copyright (c) 2026 Mohammadreza Hajianpour, MIT: see LICENSE beside this file. Unchanged below this line; "metadata.h" is this port's shim, not his.
#include "metadata.h"
#import <AVFoundation/AVFoundation.h>
#import <ImageIO/ImageIO.h>
#include <sys/stat.h>
#include <math.h>

static NSString *filePath(const void *buffer, int length) {
    if (!buffer || length <= 0 || memchr(buffer, 0, length)) return nil;
    return [[NSString alloc] initWithBytes:buffer length:length encoding:NSUTF8StringEncoding];
}

static bool append(char **cursor, char *end, const char *value) {
    if (!value) return false;
    size_t size = strlen(value) + 1;
    if (size > (size_t)(end - *cursor)) return false;
    memcpy(*cursor, value, size);
    *cursor += size;
    return true;
}

int moi_player_directory(void *buffer, int length, int capacity, int versioned) {
    @autoreleasepool {
        NSString *path = filePath(buffer, length);
        if (!path || capacity <= 0) return 0;
        NSArray *items = [NSFileManager.defaultManager contentsOfDirectoryAtPath:path error:nil];
        if (!items) return 0;
        char *cursor = buffer, *end = cursor + capacity;
        for (NSString *name in items) @autoreleasepool {
            NSString *file = [path stringByAppendingPathComponent:name];
            struct stat st;
            if (lstat(file.fileSystemRepresentation, &st) ||
                !(S_ISDIR(st.st_mode) || S_ISREG(st.st_mode))) continue;
            bool folder = S_ISDIR(st.st_mode);
            if (!append(&cursor, end, folder ? "d" : "f") ||
                !append(&cursor, end, file.UTF8String) || !append(&cursor, end, name.UTF8String)) return 0;
            if (versioned) {
                char token[128] = {0};
                if (!folder) snprintf(token, sizeof token, "%d:%llu:%ld:%ld:%lld",
                    st.st_dev, st.st_ino, st.st_mtimespec.tv_sec, st.st_mtimespec.tv_nsec, st.st_size);
                if (!append(&cursor, end, token)) return 0;
            }
        }
        return append(&cursor, end, "") ? cursor - (char *)buffer : 0;
    }
}

static AVURLAsset *localAsset(const void *buffer, int length) {
    NSString *path = filePath(buffer, length);
    struct stat st;
    if (!path || stat(path.fileSystemRepresentation, &st) || !S_ISREG(st.st_mode)) return nil;
    return [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
}

// The plugin API is synchronous. Callers perform these local reads on a worker.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
static AVMetadataItem *field(AVURLAsset *asset, AVMetadataKey key) {
    for (AVMetadataItem *item in asset.commonMetadata)
        if ([item.commonKey isEqual:key]) return item;
    return nil;
}

int moi_player_tags(void *buffer, int length, int capacity) {
    @autoreleasepool {
        AVURLAsset *asset = localAsset(buffer, length);
        if (!asset || capacity <= 0) return 0;
        double seconds = CMTimeGetSeconds(asset.duration);
        char ms[32] = {0};
        if (isfinite(seconds) && seconds >= 0)
            snprintf(ms, sizeof ms, "%.0f", seconds * 1000);
        else if (!asset.commonMetadata.count) return 0;
        char *cursor = buffer, *end = cursor + capacity;
        for (NSString *key in @[AVMetadataCommonKeyTitle, AVMetadataCommonKeyArtist, AVMetadataCommonKeyAlbumName]) {
            NSString *value = field(asset, key).stringValue ?: @"";
            if (!append(&cursor, end, value.UTF8String)) return 0;
        }
        return append(&cursor, end, ms) ? cursor - (char *)buffer : 0;
    }
}

int moi_player_cover(void *buffer, int length, int side) {
    @autoreleasepool {
        if (side < 1 || side > 1024) return 0;
        NSData *bytes = field(localAsset(buffer, length), AVMetadataCommonKeyArtwork).dataValue;
        if (bytes.length < 8 || bytes.length > 18 * 1024 * 1024 ||
            (memcmp(bytes.bytes, "\xff\xd8\xff", 3) && memcmp(bytes.bytes, "\x89PNG\r\n\x1a\n", 8))) return 0;
        CGImageSourceRef source = CGImageSourceCreateWithData((__bridge CFDataRef)bytes, NULL);
        if (!source) return 0;
        NSDictionary *options = @{(id)kCGImageSourceCreateThumbnailFromImageAlways: @YES,
                                  (id)kCGImageSourceCreateThumbnailWithTransform: @YES,
                                  (id)kCGImageSourceThumbnailMaxPixelSize: @(side)};
        CGImageRef image = CGImageSourceCreateThumbnailAtIndex(source, 0, (__bridge CFDictionaryRef)options);
        CFRelease(source);
        if (!image) return 0;
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(buffer, side, side, 8, side * 4, rgb,
            kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
        CGColorSpaceRelease(rgb);
        if (context) {
            CGContextSetBlendMode(context, kCGBlendModeCopy);
            CGContextDrawImage(context, CGRectMake(0, 0, side, side), image);
            CGContextRelease(context);
        }
        CGImageRelease(image);
        return context != NULL;
    }
}
#pragma clang diagnostic pop
