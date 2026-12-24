/*
 * libpermcache_shim.so: android::PermissionCache, which the VNDK 28 libbinder leaves out, for libpqservice.so
 * (the display HAL's picture-quality client) and libmedia.so (under the audio HAL), and the bionic-private
 * call libpdx_default_transport.so imports below libmedia. A dependency of the first two.
 *
 * Both are loaded into a client (the compositor, PulseAudio), where no permission is enforced for anyone, and
 * the process's property area is set up long before.
 */
#define EXPORT __attribute__((visibility("default")))

/* checkCallingPermission(const String16&) */
EXPORT unsigned char _ZN7android15PermissionCache22checkCallingPermissionERKNS_8String16E(const void *permission)
{
    (void)permission;
    return 1;
}

/* checkPermission(const String16&, pid_t, uid_t) */
EXPORT unsigned char _ZN7android15PermissionCache15checkPermissionERKNS_8String16Eij(const void *permission,
                                                                                    int pid, unsigned int uid)
{
    (void)permission;
    (void)pid;
    (void)uid;
    return 1;
}

EXPORT int __system_properties_init(void)
{
    return 0;
}
