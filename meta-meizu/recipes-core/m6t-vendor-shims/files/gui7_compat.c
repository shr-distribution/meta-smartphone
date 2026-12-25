/*
 * Calls of Android 7's libgui and libui that Android 9 has in another form. In libmtk_hwc_shim.so for the
 * hwcomposer, and in libm6t_camera_shim.so for the camera HAL.
 *
 * The vendor libraries allocate a GraphicBuffer themselves, with the 136 bytes it had. Android 9's has 144:
 * the vendor image recipe patches the size in each of them.
 *
 * Plain C with the mangled C++ names, 32-bit ARM only.
 */
#define EXPORT __attribute__((visibility("default")))
#define NULLPTR ((void *)0)
#define RTLD_NOW 2

extern void *dlopen(const char *name, int flags);
extern void *dlsym(void *handle, const char *symbol);

/* Not linked: a preloaded shim is there before libgui and libui are. */
static void *resolve(const char *lib, const char *symbol)
{
    void *handle = dlopen(lib, RTLD_NOW);
    return handle ? dlsym(handle, symbol) : NULLPTR;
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
