/*
 * libm6t_ril_shim.so: the two calls MediaTek added to libnetutils and mtk-ril.so needs. Both set one integer
 * on a network interface of the modem (ccmni) through a private ioctl of its driver, as the libnetutils.so
 * of the stock firmware does.
 */
#define EXPORT __attribute__((visibility("default")))

#define AF_INET 2
#define SOCK_DGRAM 2
#define IFNAMSIZ 16
#define SIOCSTXQSTATE 0x89f0 /* SIOCDEVPRIVATE + 0: stop or start the transmit queue */
#define SIOCCCMNICFG 0x89f1  /* SIOCDEVPRIVATE + 1: the modem the interface belongs to */

extern int socket(int domain, int type, int protocol);
extern int ioctl(int fd, int request, ...);
extern int close(int fd);

static int set_int(const char *ifname, int request, int value)
{
    struct {
        char name[IFNAMSIZ];
        int value;
        int unused[3];
    } ifr = { { 0 }, value, { 0 } };
    int fd, i, ret;

    for (i = 0; i < IFNAMSIZ - 1 && ifname[i]; i++)
        ifr.name[i] = ifname[i];
    fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0)
        return -1;
    ret = ioctl(fd, request, &ifr);
    close(fd);
    return ret;
}

EXPORT int ifc_set_txq_state(const char *ifname, int state)
{
    return set_int(ifname, SIOCSTXQSTATE, state);
}

EXPORT int ifc_ccmni_md_cfg(const char *ifname, int md_id)
{
    return set_int(ifname, SIOCCCMNICFG, md_id) < 0 ? -1 : 0;
}
