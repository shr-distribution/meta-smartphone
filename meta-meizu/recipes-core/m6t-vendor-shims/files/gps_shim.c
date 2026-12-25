/*
 * libm6t_gps_shim.so: mnld (Android 7) destroys a mutex a second time when GPS stops. bionic answered EBUSY then;
 * since API level 28 it aborts the process. Destroying a mutex frees nothing in bionic, it only marks it, so
 * for mnld it is left out: pthread_mutex_init() sets the mutex up again as before.
 */
#define EXPORT __attribute__((visibility("default")))

EXPORT int pthread_mutex_destroy(void *mutex)
{
    (void)mutex;
    return 0;
}
