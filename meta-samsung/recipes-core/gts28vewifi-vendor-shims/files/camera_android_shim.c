/*
 * libandroid.so for mm-qcamera-daemon only (32-bit): the motion sensor functions the camera's statistics
 * libraries (libmmcamera2_stats_modules.so, libmm-als.so) use, on a system without a sensor service.
 *
 * The real Android 11 libandroid.so brings in libandroid_runtime, libhwui and libmedia, about 90 libraries, which do
 * not load against the VNDK of the Android 16 GSI, and it would wait for a "sensorservice" that LuneOS does
 * not have. The callers handle a missing sensor ("Gravity sensor not found!"): no default sensor, no events.
 *
 * The looper is real, because the callers' thread polls it every 100 ms and is woken up to stop: one eventfd per
 * thread. A slot is taken over when its thread is gone.
 */
#define EXPORT __attribute__((visibility("default")))
#define SLOTS 32
#define POLL_WAKE (-1)
#define POLL_TIMEOUT (-3)
#define POLL_ERROR (-4)

struct pollfd { int fd; short events, revents; };
struct looper { int tid; int fd; };

/* bionic; the daemon has libc.so loaded */
extern int eventfd(unsigned int count, int flags);
extern int poll(struct pollfd *fds, unsigned int n, int timeout);
extern int read(int fd, void *buf, unsigned int n);
extern int write(int fd, const void *buf, unsigned int n);
extern int getpid(void);
extern int gettid(void);
extern int tgkill(int pid, int tid, int sig);

#define EFD_FLAGS (02000000 | 04000)	/* O_CLOEXEC | O_NONBLOCK */

static struct looper loopers[SLOTS];
static volatile int busy;
static int manager;			/* only its address is used */

static void lock(void)
{
	struct pollfd none = { -1, 0, 0 };

	while (__sync_lock_test_and_set(&busy, 1))
		poll(&none, 1, 1);
}

static void unlock(void)
{
	__sync_lock_release(&busy);
}

EXPORT void *ALooper_forThread(void)
{
	int i, tid = gettid();

	for (i = 0; i < SLOTS; i++)
		if (loopers[i].tid == tid)
			return &loopers[i];
	return 0;
}

EXPORT void *ALooper_prepare(int opts)
{
	struct looper *l = ALooper_forThread();
	int i, tid = gettid();

	(void)opts;
	if (l)
		return l;
	lock();
	for (i = 0; i < SLOTS && !l; i++)
		if (!loopers[i].tid || tgkill(getpid(), loopers[i].tid, 0))
			l = &loopers[i];
	if (l) {
		long long old;

		if (!l->tid)
			l->fd = eventfd(0, EFD_FLAGS);
		else
			read(l->fd, &old, sizeof(old));
		if (l->fd < 0) {
			l->tid = 0;
			l = 0;
		} else {
			l->tid = tid;
		}
	}
	unlock();
	return l;
}

EXPORT void ALooper_acquire(void *looper) { (void)looper; }
EXPORT void ALooper_release(void *looper) { (void)looper; }

EXPORT void ALooper_wake(void *looper)
{
	long long one = 1;

	if (looper)
		write(((struct looper *)looper)->fd, &one, sizeof(one));
}

EXPORT int ALooper_pollOnce(int timeout, int *fd, int *events, void **data)
{
	struct looper *l = ALooper_forThread();
	struct pollfd p = { l ? l->fd : -1, 1 /* POLLIN */, 0 };
	long long n;
	int r;

	if (fd)
		*fd = 0;
	if (events)
		*events = 0;
	if (data)
		*data = 0;
	r = poll(&p, 1, l ? timeout : 100);
	if (!l || r < 0)
		return POLL_ERROR;
	if (!r)
		return POLL_TIMEOUT;
	read(l->fd, &n, sizeof(n));
	return POLL_WAKE;
}

EXPORT void *ASensorManager_getInstance(void) { return &manager; }
EXPORT void *ASensorManager_getInstanceForPackage(const char *name) { (void)name; return &manager; }
EXPORT const void *ASensorManager_getDefaultSensor(void *m, int type) { (void)m; (void)type; return 0; }
EXPORT int ASensorManager_getSensorList(void *m, void *list) { (void)m; if (list) *(void **)list = 0; return 0; }
EXPORT void *ASensorManager_createEventQueue(void *m, void *looper, int ident, void *cb, void *data)
{
	(void)m; (void)looper; (void)ident; (void)cb; (void)data;
	return &manager;
}
EXPORT int ASensorManager_destroyEventQueue(void *m, void *queue) { (void)m; (void)queue; return 0; }

EXPORT int ASensorEventQueue_enableSensor(void *q, const void *s) { (void)q; (void)s; return -22; }
EXPORT int ASensorEventQueue_disableSensor(void *q, const void *s) { (void)q; (void)s; return 0; }
EXPORT int ASensorEventQueue_setEventRate(void *q, const void *s, int us) { (void)q; (void)s; (void)us; return -22; }
EXPORT int ASensorEventQueue_getEvents(void *q, void *ev, unsigned int n) { (void)q; (void)ev; (void)n; return 0; }

EXPORT const char *ASensor_getName(const void *s) { (void)s; return ""; }
EXPORT const char *ASensor_getVendor(const void *s) { (void)s; return ""; }
EXPORT int ASensor_getMinDelay(const void *s) { (void)s; return 0; }
