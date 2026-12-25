// SPDX-License-Identifier: Apache-2.0
/*
 * android::Region as Android 7 laid it out, for libGLES_mali.so.
 *
 * The driver keeps the damage of a surface in a Region that it allocates itself, with the 20 bytes it had: a
 * Vector<Rect>, whose array and count it reads directly (Region::getBounds() was inline). Android 9 still has that
 * layout. In the Android 17 of Waydroid, which runs on this driver, a Region is several times as big and begins
 * differently: libui wrote past the end of the driver's, and the driver took something else for the array.
 *
 * So the driver calls these instead, under a name of their own (HALIUM_LEGACY_BYTE_PATCHES of the vendor image turns
 * its "Region" into "Regio7"). They let the libui of the running system do the work on a Region of its own size, and
 * keep the two fields the driver reads up to date.
 */
#define EXPORT __attribute__((visibility("default")))
#define NULLPTR ((void *)0)
#define RTLD_NOW_LP32 0 /* bionic: 2, the usual value, is RTLD_GLOBAL in 32-bit programs */

/* More than any known Region has: 20 bytes up to Android 11, about 80 with the inline storage of later ones. */
#define REAL_REGION_SIZE 512

struct rect {
    int left, top, right, bottom;
};

struct region7 {
    void *real;               /* the vtable of the Vector, which the driver has no use for */
    const struct rect *rects; /* the rectangles, and after them, if there is more than one, their bounds */
    unsigned int count;       /* of all of these */
    unsigned int flags;
    unsigned int item_size;
};

_Static_assert(sizeof(struct region7) == 20, "Region of Android 7");

extern void *dlopen(const char *name, int flags);
extern void *dlsym(void *handle, const char *name);
extern void *calloc(__SIZE_TYPE__ count, __SIZE_TYPE__ size);
extern void free(void *ptr);
extern void __android_log_assert(const char *cond, const char *tag, const char *fmt, ...) __attribute__((noreturn));

typedef void (*region_fn)(void *self);
typedef void (*set_fn)(void *self, int w, int h);
typedef void *(*rect_fn)(void *self, const struct rect *rect);
typedef const struct rect *(*array_fn)(const void *self, unsigned int *count);

/* dlsym() finds the library's functions as they are now; threads that get here together find the same. */
static void *libui_symbol(void **cache, const char *name)
{
    void *sym = __atomic_load_n(cache, __ATOMIC_ACQUIRE);

    if (!sym) {
        void *libui = dlopen("libui.so", RTLD_NOW_LP32);

        sym = libui ? dlsym(libui, name) : NULLPTR;
        if (!sym)
            __android_log_assert(NULLPTR, "m6t-region", "libui.so has no %s", name);
        __atomic_store_n(cache, sym, __ATOMIC_RELEASE);
    }
    return sym;
}

#define LIBUI(type, name) \
    __extension__({ static void *cache; (type)libui_symbol(&cache, name); })

static void update(struct region7 *self)
{
    unsigned int n = 0;

    self->rects = LIBUI(array_fn, "_ZNK7android6Region8getArrayEPj")(self->real, &n);
    self->count = n > 1 ? n + 1 : 1;
}

EXPORT void *_ZN7android6Regio7C1Ev(struct region7 *self)
{
    self->real = calloc(1, REAL_REGION_SIZE);
    if (!self->real)
        __android_log_assert(NULLPTR, "m6t-region", "out of memory");
    self->flags = 0;
    self->item_size = sizeof(struct rect);
    LIBUI(region_fn, "_ZN7android6RegionC1Ev")(self->real);
    update(self);
    return self;
}

EXPORT void *_ZN7android6Regio7D1Ev(struct region7 *self)
{
    LIBUI(region_fn, "_ZN7android6RegionD1Ev")(self->real);
    free(self->real);
    self->real = NULLPTR;
    self->rects = NULLPTR;
    self->count = 0;
    return self;
}

EXPORT void _ZN7android6Regio75clearEv(struct region7 *self)
{
    LIBUI(region_fn, "_ZN7android6Region5clearEv")(self->real);
    update(self);
}

EXPORT void _ZN7android6Regio73setEii(struct region7 *self, int w, int h)
{
    LIBUI(set_fn, "_ZN7android6Region3setEii")(self->real, w, h);
    update(self);
}

EXPORT void *_ZN7android6Regio76orSelfERKNS_4RectE(struct region7 *self, const struct rect *rect)
{
    LIBUI(rect_fn, "_ZN7android6Region6orSelfERKNS_4RectE")(self->real, rect);
    update(self);
    return self;
}

EXPORT void *_ZN7android6Regio712subtractSelfERKNS_4RectE(struct region7 *self, const struct rect *rect)
{
    LIBUI(rect_fn, "_ZN7android6Region12subtractSelfERKNS_4RectE")(self->real, rect);
    update(self);
    return self;
}

EXPORT const struct rect *_ZNK7android6Regio78getArrayEPj(const struct region7 *self, unsigned int *count)
{
    return LIBUI(array_fn, "_ZNK7android6Region8getArrayEPj")(self->real, count);
}
