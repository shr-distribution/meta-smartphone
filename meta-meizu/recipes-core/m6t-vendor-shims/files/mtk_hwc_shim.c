/*
 * libmtk_hwc_shim.so: symbols the MT6750 graphics libraries (hwcomposer.mt6750.so with libui_ext and
 * libgui_ext, gralloc.mt6750.so) want and no library of the GSI or its VNDK 28 snapshot has. Preloaded into
 * the composer and allocator services of the container, together with mtk_compat.c and gui7_compat.c.
 *
 * Plain C with the mangled C++ names, 32-bit ARM only.
 */
#define EXPORT __attribute__((visibility("default")))
#define NULLPTR ((void *)0)

extern int close(int fd);

/* android::Fence::Fence(): the reference count of LightRefBase, then int mFenceFd. */
EXPORT void _ZN7android5FenceC1Ev(int *self)
{
    self[0] = 0;
    self[1] = -1;
}

/* android::Fence::~Fence() */
EXPORT void _ZN7android5FenceD1Ev(int *self)
{
    if (self[1] >= 0)
        close(self[1]);
}

/* android::IDumpTunnel::asInterface(const sp<IBinder>&), MediaTek's debug dump: there is none. */
EXPORT void _ZN7android11IDumpTunnel11asInterfaceERKNS_2spINS_7IBinderEEE(void **ret, const void *binder)
{
    (void)binder;
    *ret = NULLPTR;
}

/* android::PermissionCache::checkCallingPermission(const String16&): neither service enforces one. */
EXPORT unsigned char _ZN7android15PermissionCache22checkCallingPermissionERKNS_8String16E(const void *permission)
{
    (void)permission;
    return 1;
}
