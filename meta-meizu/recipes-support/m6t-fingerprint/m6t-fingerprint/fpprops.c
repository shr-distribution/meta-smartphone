/*
 * System properties for the Android 7 fingerprint programs, kept in files.
 *
 * The C library of Android 7 can not read the property store of Android 16.
 * Loaded before it (LD_PRELOAD), this keeps the properties these programs use
 * among themselves in /data/props, one file for each.
 */
#include <stddef.h>

int open(const char *path, int flags, ...);
long read(int fd, void *buf, size_t count);
long write(int fd, const void *buf, size_t count);
int close(int fd);
int rename(const char *from, const char *to);

#define O_RDONLY 0
#define O_WRONLY 01
#define O_CREAT 0100
#define O_TRUNC 01000
#define VALUE_MAX 92
#define PATH_LEN 160

static int make_path(char *out, const char *dir, const char *key)
{
    int n = 0;

    while (*dir)
        out[n++] = *dir++;
    while (*key) {
        if (*key == '/' || n >= PATH_LEN - 1)
            return -1;
        out[n++] = *key++;
    }
    out[n] = '\0';
    return 0;
}

int __system_property_get(const char *key, char *value)
{
    char path[PATH_LEN];
    long n = 0;
    int fd;

    value[0] = '\0';
    if (make_path(path, "/data/props/", key))
        return 0;
    fd = open(path, O_RDONLY);
    if (fd < 0)
        return 0;
    n = read(fd, value, VALUE_MAX - 1);
    close(fd);
    if (n < 0)
        n = 0;
    while (n > 0 && value[n - 1] == '\n')
        n--;
    value[n] = '\0';
    return (int)n;
}

int __system_property_set(const char *key, const char *value)
{
    char path[PATH_LEN];
    char temp[PATH_LEN];
    size_t len = 0;
    long n;
    int fd;

    if (make_path(path, "/data/props/", key) || make_path(temp, "/data/props/.", key))
        return -1;
    while (value && value[len])
        len++;
    if (len >= VALUE_MAX)
        return -1;
    fd = open(temp, O_WRONLY | O_CREAT | O_TRUNC, 0644);
    if (fd < 0)
        return -1;
    n = len ? write(fd, value, len) : 0;
    close(fd);
    if (n != (long)len)
        return -1;
    return rename(temp, path);
}

int property_get(const char *key, char *value, const char *default_value)
{
    int n = __system_property_get(key, value);

    if (n == 0 && default_value) {
        while (default_value[n] && n < VALUE_MAX - 1) {
            value[n] = default_value[n];
            n++;
        }
        value[n] = '\0';
    }
    return n;
}

int property_set(const char *key, const char *value)
{
    return __system_property_set(key, value);
}
