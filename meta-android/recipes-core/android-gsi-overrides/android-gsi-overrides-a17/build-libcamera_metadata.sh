#!/bin/sh
# Rebuild libcamera_metadata.so in this folder from AOSP Android 17.
#
# The library is bionic code, which this layer's toolchain cannot build, so it
# is kept here prebuilt; this script is how it was made. Needs git, curl and
# the Android NDK r27c (https://developer.android.com/ndk/downloads):
#
#   NDK=/path/to/android-ndk-r27c ./build-libcamera_metadata.sh
#
# Same source, NDK and flags give the same file (sha256 in the recipe).
set -eu
: "${NDK:?set NDK to the Android NDK r27c folder}"
TAG=android-17.0.0_r2
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

git clone -q --depth 1 --branch "$TAG" --filter=blob:none --sparse \
    https://android.googlesource.com/platform/system/media media
git -C media sparse-checkout set camera private/camera

mkdir -p shim/cutils shim/log
curl -sSfL "https://android.googlesource.com/platform/system/core/+/refs/tags/$TAG/libcutils/include/cutils/compiler.h?format=TEXT" \
    | base64 -d > shim/cutils/compiler.h

# Just what camera_metadata.c takes from the platform's <log/log.h>: ALOGE,
# and android_errorWriteLog(), which liblog has as __android_log_error_write()
# (not in the NDK's stubs, resolved on the device).
cat > shim/log/log.h <<'H'
#pragma once
#include <stdint.h>
#include <android/log.h>
#ifndef LOG_TAG
#define LOG_TAG NULL
#endif
#define ALOGE(...) ((void)__android_log_print(ANDROID_LOG_ERROR, LOG_TAG, __VA_ARGS__))
int __android_log_error_write(int tag, const char* sub_tag, int32_t uid,
                              const char* data, uint32_t data_len);
#define android_errorWriteLog(tag, subTag) \
    __android_log_error_write(tag, subTag, -1, NULL, 0)
H

bin=$NDK/toolchains/llvm/prebuilt/linux-x86_64/bin
"$bin/aarch64-linux-android30-clang" -O2 -fPIC -shared -Wall -Wextra -Werror \
    -Ishim -Imedia/camera/include -Imedia/private/camera/include \
    media/camera/src/camera_metadata.c \
    -Wl,-soname,libcamera_metadata.so -Wl,--build-id=sha1 -llog \
    -o libcamera_metadata.so
"$bin/llvm-strip" --strip-unneeded -o "$here/libcamera_metadata.so" libcamera_metadata.so
sha256sum "$here/libcamera_metadata.so"
