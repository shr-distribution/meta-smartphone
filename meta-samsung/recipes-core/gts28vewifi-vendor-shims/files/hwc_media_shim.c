/*
 * libgts28vewifi_hwc_shim.so: what hwcomposer.msm8952.so (LineageOS 18.1) uses of libmedia.so.
 *
 * The composer HAL links the Android 11 libmedia.so for three functions of IMediaDeathNotifier, to hear
 * when the media server dies during secure video playback. That library cannot load on the GSI: it needs
 * libandroidicu.so, which nothing provides to the vendor. There is no media.player service here either,
 * and the real addObitRecipient() looks it up while the composer starts.
 *
 * addObitRecipient() and removeObitRecipient() take a reference and return nothing.
 * getMediaPlayerService() returns an sp<> by value, through the pointer in x8 on arm64; the only caller
 * (QClient::notifyCallback) checks it for null and just releases it.
 */
#if !defined(__aarch64__)
#error "arm64 only: the hidden return pointer is x8"
#endif
#define EXPORT __attribute__((visibility("default")))

EXPORT void _ZN7android19IMediaDeathNotifier16addObitRecipientERKNS_2wpIS0_EE(void) { }
EXPORT void _ZN7android19IMediaDeathNotifier19removeObitRecipientERKNS_2wpIS0_EE(void) { }

__asm__(
"    .text\n"
"    .align 2\n"
"    .global _ZN7android19IMediaDeathNotifier21getMediaPlayerServiceEv\n"
"    .type _ZN7android19IMediaDeathNotifier21getMediaPlayerServiceEv, %function\n"
"_ZN7android19IMediaDeathNotifier21getMediaPlayerServiceEv:\n"
"    str xzr, [x8]\n"
"    ret\n"
"    .size _ZN7android19IMediaDeathNotifier21getMediaPlayerServiceEv, . - _ZN7android19IMediaDeathNotifier21getMediaPlayerServiceEv\n"
);
