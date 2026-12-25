/*
 * libm6t_camera_shim.so: symbols the MT6750 camera HAL (Android 7) wants and no library of Android 9 or its
 * VNDK snapshot has. A dependency of the camera libraries that use them, together with gui7_compat.c.
 *
 * Plain C with the mangled C++ names, 32-bit ARM only.
 */
#define EXPORT __attribute__((visibility("default")))
#define NULLPTR ((void *)0)
#define RTLD_NOW 2

extern void *dlopen(const char *name, int flags);
extern void *dlsym(void *handle, const char *symbol);
extern void __android_log_assert(const char *cond, const char *tag, const char *fmt, ...)
    __attribute__((noreturn));

/* GraphicBuffer(w, h, format, usage, stride, handle, keepOwnership): Android 9 adds a layer count. */
typedef void (*wrap_handle_t)(void *self, unsigned int w, unsigned int h, int format, unsigned int layers,
                              unsigned int usage, unsigned int stride, void *handle, unsigned char keep);
EXPORT void _ZN7android13GraphicBufferC1EjjijjP13native_handleb(void *self, unsigned int w, unsigned int h,
                                                                int format, unsigned int usage,
                                                                unsigned int stride, void *handle,
                                                                unsigned char keep)
{
    static wrap_handle_t construct;
    void *libui;

    if (!construct) {
        libui = dlopen("libui.so", RTLD_NOW);
        if (libui)
            construct = (wrap_handle_t)dlsym(libui, "_ZN7android13GraphicBufferC1EjjijjjP13native_handleb");
        if (!construct)
            __android_log_assert(NULLPTR, "m6t-camera-shim", "no GraphicBuffer constructor in libui");
    }
    construct(self, w, h, format, 1, usage, stride, handle, keep);
}

/*
 * SensorManager: the HAL looks at the motion sensors for its shake detection. In Android 9 the class is in
 * libsensor, which a vendor process does not get. Here there are no sensors: libcam.utils.sensorlistener then
 * refuses to enable one, and the rest goes on without.
 */
EXPORT void *_ZN7android13SensorManager21getInstanceForPackageERKNS_8String16E(const void *package)
{
    static int manager;

    (void)package;
    return &manager;
}

EXPORT const void *_ZN7android13SensorManager16getDefaultSensorEi(void *self, int type)
{
    (void)self;
    (void)type;
    return NULLPTR;
}

/* It returns an sp<SensorEventQueue>, so the first argument is where to put it. */
EXPORT void _ZN7android13SensorManager16createEventQueueENS_7String8Ei(void **ret, void *self,
                                                                       const void *name, int mode)
{
    (void)self;
    (void)name;
    (void)mode;
    *ret = NULLPTR;
}

EXPORT int _ZNK7android16SensorEventQueue5getFdEv(const void *self)
{
    (void)self;
    return -1;
}

EXPORT int _ZN7android16SensorEventQueue4readEP12ASensorEventj(void *self, void *events, unsigned int count)
{
    (void)self;
    (void)events;
    (void)count;
    return -1;
}

EXPORT int _ZNK7android16SensorEventQueue12enableSensorEPKNS_6SensorE(const void *self, const void *sensor)
{
    (void)self;
    (void)sensor;
    return -1;
}

EXPORT int _ZNK7android16SensorEventQueue13disableSensorEPKNS_6SensorE(const void *self, const void *sensor)
{
    (void)self;
    (void)sensor;
    return -1;
}

EXPORT int _ZNK7android16SensorEventQueue12setEventRateEPKNS_6SensorEx(const void *self, const void *sensor,
                                                                      long long ns)
{
    (void)self;
    (void)sensor;
    (void)ns;
    return -1;
}

/*
 * What only the effects of the Flyme camera app use (libeffecthal.base, libvfb_render), which are linked to the
 * HAL. Those libraries allocate the objects with the sizes of Android 7, so it is no use to pass the calls on.
 */
static void __attribute__((noreturn)) unsupported(const char *what)
{
    __android_log_assert(NULLPTR, "m6t-camera-shim", "camera effects are not supported: %s", what);
}

EXPORT void _ZN7android13GraphicBufferC1EP19ANativeWindowBufferb(void)
{
    unsupported("GraphicBuffer(ANativeWindowBuffer *, bool)");
}

EXPORT void _ZN7android18BufferItemConsumerC1ERKNS_2spINS_22IGraphicBufferConsumerEEEjib(void)
{
    unsupported("BufferItemConsumer");
}

EXPORT void _ZN7android18BufferItemConsumer7setNameERKNS_7String8E(void)
{
    unsupported("BufferItemConsumer::setName");
}

EXPORT void _ZNK7android10GLConsumer16getCurrentBufferEv(void)
{
    unsupported("GLConsumer::getCurrentBuffer");
}

/*
 * In place of libraries of the Flyme system image that the camera libraries are linked to: libmeizucamera (a
 * hook into Flyme's own camera service), libcamera_bokehutils, libarcsoft_high_dynamic_range and
 * libarcsoft_beautyshot (algorithms of the Flyme camera app), libjnigraphics. The algorithms do nothing or say
 * that they do not work, the callers then leave the picture as it is.
 */

/* MZCameraService::attachCamera(MeizuCamera *, unsigned int *), and dettachCamera: 0 is success. */
EXPORT int _ZN7android5meizu6camera15MZCameraService12attachCameraEPNS1_11MeizuCameraEPj(void *camera,
                                                                                         unsigned int *id)
{
    (void)camera;
    (void)id;
    return 0;
}

EXPORT int _ZN7android5meizu6camera15MZCameraService13dettachCameraEPNS1_11MeizuCameraEPj(void *camera,
                                                                                          unsigned int *id)
{
    (void)camera;
    (void)id;
    return 0;
}

/*
 * BSTStillBokeh and BSTPreviewBokeh: ParamsManager asks the still one for its number of free tasks whenever a
 * camera is opened, without looking for NULL. So these are objects whose every virtual function returns 0. The
 * highest entry that the camera libraries call is the 20th.
 */
static int bokeh_nothing(void)
{
    return 0;
}

#define FOUR(x) x, x, x, x
static int (*const bokeh_vtable[])(void) = {
    FOUR(FOUR(bokeh_nothing)), FOUR(FOUR(bokeh_nothing))
};
static const struct {
    int (*const *vtable)(void);
    int unused[15];
} bokeh = { bokeh_vtable, { 0 } };

EXPORT const void *_ZN7android13BSTStillBokeh14createInstanceEv(void)
{
    return &bokeh;
}

EXPORT const void *_ZN7android15BSTPreviewBokeh14createInstanceEv(void)
{
    return &bokeh;
}

/*
 * Metadata of the IMX278, the rear camera: what it can do and the defaults of a request. The HAL looks the functions up by the name of the sensor, and
 * the vendor has none for this one: Flyme uses the rear camera with the old camera interface, which needs none.
 * Without them the camera has no characteristics and Android 16 leaves it out. These are the ones of the
 * OV13855, the other 13 megapixel sensor of the vendor, with the same lens class and flash.
 */
#define RTLD_DEFAULT ((void *)0xffffffffU)

static int ov13855_metadata(const char *symbol, void *metadata, int request)
{
    int (*construct)(void *, int) = (int (*)(void *, int))dlsym(RTLD_DEFAULT, symbol);

    return construct ? construct(metadata, request) : 0;
}

#define IMX278_METADATA(part) \
    EXPORT int constructCustStaticMetadata_DEVICE_##part##_SENSOR_DRVNAME_IMX278_MIPI_RAW(void *metadata) \
    { \
        return ov13855_metadata("constructCustStaticMetadata_DEVICE_" #part "_SENSOR_DRVNAME_OV13855_MIPI_RAW", \
                                metadata, 0); \
    }

/* The defaults of a request, by its kind: preview, picture, recording and so on. */
EXPORT int constructCustRequestMetadata_DEVICE_SENSOR_DRVNAME_IMX278_MIPI_RAW(void *metadata, int request)
{
    return ov13855_metadata("constructCustRequestMetadata_DEVICE_SENSOR_DRVNAME_OV13855_MIPI_RAW", metadata,
                            request);
}

IMX278_METADATA(LENS)
IMX278_METADATA(CAMERA)
IMX278_METADATA(FLASHLIGHT)
IMX278_METADATA(SENSOR)
IMX278_METADATA(TUNING_3A)
IMX278_METADATA(FEATURE)
IMX278_METADATA(REQUEST)
IMX278_METADATA(SCALER)

/* ArcSoft's HDR and beauty algorithms, and Android's libjnigraphics for a time stamp in pictures. */
#define MERR_UNSUPPORTED 3

EXPORT int ARC_HDR_Init(void) { return MERR_UNSUPPORTED; }
EXPORT int ARC_HDR_Uninit(void) { return MERR_UNSUPPORTED; }
EXPORT int ARC_HDR_GetDefaultParam(void) { return MERR_UNSUPPORTED; }
EXPORT int ARC_HDR_PreProcess(void) { return MERR_UNSUPPORTED; }
EXPORT int ARC_HDR_Process(void) { return MERR_UNSUPPORTED; }

/* Create_BeautyShot_Image_Algorithm(int id, BeautyShot_Image_Algorithm **algorithm): 0 is success. */
EXPORT int Create_BeautyShot_Image_Algorithm(int id, void **algorithm)
{
    (void)id;
    *algorithm = NULLPTR;
    return MERR_UNSUPPORTED;
}

EXPORT int AndroidBitmap_getInfo(void) { return -1; }
EXPORT int AndroidBitmap_lockPixels(void) { return -1; }
EXPORT int AndroidBitmap_unlockPixels(void) { return -1; }
