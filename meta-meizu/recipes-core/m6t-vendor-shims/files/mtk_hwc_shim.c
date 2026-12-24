/*
 * libmtk_hwc_shim.so: symbols the MT6750 graphics libraries (hwcomposer.mt6750.so with libui_ext and
 * libgui_ext, gralloc.mt6750.so) want and no library of the GSI or its VNDK 28 snapshot has. Preloaded into
 * the composer and allocator services of the container, together with mtk_compat.c.
 *
 * Plain C with the mangled C++ names, 32-bit ARM only.
 */
#define EXPORT __attribute__((visibility("default")))
#define NULLPTR ((void *)0)
#define RTLD_NOW 2

extern int close(int fd);
extern void *dlopen(const char *name, int flags);
extern void *dlsym(void *handle, const char *symbol);

/* This library is preloaded, so libgui and libui are not there yet when it is linked. */
static void *resolve(const char *lib, const char *symbol)
{
    void *handle = dlopen(lib, RTLD_NOW);
    return handle ? dlsym(handle, symbol) : NULLPTR;
}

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

/*
 * BufferQueue::createBufferQueue(sp<IGraphicBufferProducer>*, sp<IGraphicBufferConsumer>*,
 * const sp<IGraphicBufferAlloc>&), the Android 7 form. Android 9 has no allocator argument and a
 * "consumer is SurfaceFlinger" one instead.
 */
typedef void (*create_buffer_queue_t)(void *producer, void *consumer, unsigned char is_surfaceflinger);
EXPORT void _ZN7android11BufferQueue17createBufferQueueEPNS_2spINS_22IGraphicBufferProducerEEEPNS1_INS_22IGraphicBufferConsumerEEERKNS1_INS_19IGraphicBufferAllocEEE(void *producer, void *consumer, const void *alloc)
{
    static create_buffer_queue_t create;

    (void)alloc;
    if (!create)
        create = (create_buffer_queue_t)resolve("libgui.so",
            "_ZN7android11BufferQueue17createBufferQueueEPNS_2spINS_22IGraphicBufferProducerEEEPNS1_INS_22IGraphicBufferConsumerEEEb");
    if (create)
        create(producer, consumer, 0);
}

/*
 * GraphicBuffer(uint32_t w, uint32_t h, PixelFormat, uint32_t usage). Android 9 has a std::string name after
 * these; an all-zero libc++ string is an empty one.
 */
typedef void (*graphic_buffer_t)(void *self, unsigned int w, unsigned int h, int format, unsigned int usage,
                                 void *name);
EXPORT void _ZN7android13GraphicBufferC1Ejjij(void *self, unsigned int w, unsigned int h, int format,
                                              unsigned int usage)
{
    static graphic_buffer_t construct;
    unsigned int name[4] = { 0, 0, 0, 0 };

    if (!construct)
        construct = (graphic_buffer_t)resolve("libui.so",
            "_ZN7android13GraphicBufferC1EjjijNSt3__112basic_stringIcNS1_11char_traitsIcEENS1_9allocatorIcEEEE");
    if (construct)
        construct(self, w, h, format, usage, name);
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
