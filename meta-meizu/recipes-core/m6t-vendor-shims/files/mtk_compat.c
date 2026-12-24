/*
 * What the MT6750 libraries were linked against and today's bionic keeps to itself: the float to 64-bit
 * integer conversions and a few other ARM EABI and GNU helpers, the pixel fills of the old libcutils, and
 * android::CallStack, which gralloc.mt6750.so only constructs and destroys to log a backtrace on an error.
 *
 * On its own this is libmali_compat.so, a dependency of libGLES_mali.so and gralloc.mt6750.so, which the
 * compositor on the host loads as well. It must not export anything libui or libgui also has: those stubs
 * are in mtk_hwc_shim.c, for the container services only.
 *
 * The conversions work on the bit pattern, so that the compiler does not turn them into calls of themselves.
 * The run-time ABI passes float arguments in core registers whatever the float ABI of the build.
 */
#define EXPORT __attribute__((visibility("default")))
#define BASE_PCS __attribute__((pcs("aapcs")))

typedef __SIZE_TYPE__ size_t;
typedef unsigned long long u64;
typedef long long s64;

extern void *memcpy(void *dst, const void *src, size_t n);
extern void *memset(void *dst, int value, size_t n);
extern char *strerror(int errnum);

#define S64_MAX 0x7FFFFFFFFFFFFFFFLL
#define S64_MIN (-S64_MAX - 1)
#define U64_MAX 0xFFFFFFFFFFFFFFFFULL

EXPORT BASE_PCS s64 __aeabi_d2lz(double value);
EXPORT BASE_PCS s64 __aeabi_f2lz(float value);
EXPORT BASE_PCS u64 __aeabi_f2ulz(float value);

/* mantissa * 2^shift with the sign, saturated; shift is below 11 for a double and below 40 for a float */
static s64 to_s64(int negative, u64 mantissa, int shift)
{
    u64 r = shift >= 0 ? mantissa << shift : mantissa >> -shift;

    if (r > (u64)S64_MAX)
        return negative ? S64_MIN : S64_MAX;
    return negative ? -(s64)r : (s64)r;
}

BASE_PCS s64 __aeabi_d2lz(double value)
{
    union { double d; u64 bits; } u = { .d = value };
    int negative = (int)(u.bits >> 63);
    int exponent = (int)((u.bits >> 52) & 0x7FF);

    if (exponent < 1023)
        return 0;
    if (exponent - 1075 >= 11)
        return negative ? S64_MIN : S64_MAX;
    return to_s64(negative, (u.bits & 0xFFFFFFFFFFFFFULL) | 0x10000000000000ULL, exponent - 1075);
}

BASE_PCS s64 __aeabi_f2lz(float value)
{
    union { float f; unsigned int bits; } u = { .f = value };
    int negative = (int)(u.bits >> 31);
    int exponent = (int)((u.bits >> 23) & 0xFF);

    if (exponent < 127)
        return 0;
    if (exponent - 150 >= 40)
        return negative ? S64_MIN : S64_MAX;
    return to_s64(negative, (u.bits & 0x7FFFFF) | 0x800000, exponent - 150);
}

BASE_PCS u64 __aeabi_f2ulz(float value)
{
    union { float f; unsigned int bits; } u = { .f = value };
    int exponent = (int)((u.bits >> 23) & 0xFF);
    u64 mantissa = (u.bits & 0x7FFFFF) | 0x800000;
    int shift = exponent - 150;

    if (u.bits >> 31 || exponent < 127)
        return 0;
    if (shift >= 41)
        return U64_MAX;
    return shift >= 0 ? mantissa << shift : mantissa >> -shift;
}

/* The size of both is in bytes. */
EXPORT void android_memset16(unsigned short *dst, unsigned short value, size_t size)
{
    for (size /= 2; size; size--)
        *dst++ = value;
}

EXPORT void android_memset32(unsigned int *dst, unsigned int value, size_t size)
{
    for (size /= 4; size; size--)
        *dst++ = value;
}

EXPORT void __aeabi_memcpy(void *dst, const void *src, size_t n)
{
    memcpy(dst, src, n);
}

EXPORT void __aeabi_memclr8(void *dst, size_t n)
{
    memset(dst, 0, n);
}

EXPORT int __aeabi_atexit(void *object, void (*destructor)(void *), void *dso)
{
    (void)object;
    (void)destructor;
    (void)dso;
    return 0;
}

EXPORT char *__gnu_strerror_r(int errnum, char *buf, size_t size)
{
    const char *s = strerror(errnum);
    size_t i;

    if (!buf || !size)
        return buf;
    for (i = 0; s[i] && i < size - 1; i++)
        buf[i] = s[i];
    buf[i] = 0;
    return buf;
}

EXPORT void *__gnu_Unwind_Find_exidx(void *pc, int *count)
{
    (void)pc;
    if (count)
        *count = 0;
    return (void *)0;
}

/* android::CallStack::CallStack(const char *logtag, int32_t ignoreDepth) and the destructor */
EXPORT void _ZN7android9CallStackC1EPKci(void *self, const char *logtag, int ignore_depth)
{
    (void)self;
    (void)logtag;
    (void)ignore_depth;
}

EXPORT void _ZN7android9CallStackD1Ev(void *self)
{
    (void)self;
}
