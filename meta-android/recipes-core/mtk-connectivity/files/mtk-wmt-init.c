// SPDX-License-Identifier: Apache-2.0
/*
 * Initialise a WMT-era MediaTek combo driver that is built into the kernel.
 *
 * With CONFIG_MTK_COMBO=y the kernel registers /dev/wmtdetect at boot and then
 * waits: the WMT, Bluetooth, GPS, FM and Wi-Fi drivers register only when user
 * space sends COMBO_IOCTL_DO_MODULE_INIT with the chip id. On Android that is
 * /vendor/bin/wmt_loader. A 32-bit GSI cannot run a 64-bit wmt_loader (the
 * Meizu M6T), and then /dev/wmtWifi and /dev/stpbt never appear. The kernel
 * does all the work, so make the same calls from here.
 *
 * This is the older sibling of mtk-conninfra-init.c, which does it for the
 * connac era. Only a chip that is part of the SoC is handled; an external
 * combo chip also has to be powered on and detected first.
 */

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

/* connectivity/common/common_detect/wmt_detect.h */
#define WMT_DETECT_DEV "/dev/wmtdetect"
#define WMT_DETECT_IOC_MAGIC 'w'
#define COMBO_IOCTL_SET_CHIP_ID     _IOW(WMT_DETECT_IOC_MAGIC, 1, int)
#define COMBO_IOCTL_GET_SOC_CHIP_ID _IOR(WMT_DETECT_IOC_MAGIC, 3, int)
#define COMBO_IOCTL_DO_MODULE_INIT  _IOR(WMT_DETECT_IOC_MAGIC, 4, int)
#define COMBO_IOCTL_MODULE_CLEANUP  _IOR(WMT_DETECT_IOC_MAGIC, 5, int)

/* Registered by the init, so its presence means someone has done it already. */
#define WMT_DEV "/dev/stpwmt"

int main(void)
{
	int fd, chipid, ret;

	if (access(WMT_DEV, F_OK) == 0) {
		printf("mtk-wmt-init: %s exists, already initialised\n", WMT_DEV);
		return 0;
	}

	fd = open(WMT_DETECT_DEV, O_RDWR | O_CLOEXEC);
	if (fd < 0) {
		if (errno == ENOENT) {
			printf("mtk-wmt-init: no %s, nothing to do\n",
			       WMT_DETECT_DEV);
			return 0;
		}
		fprintf(stderr, "mtk-wmt-init: open %s: %s\n",
			WMT_DETECT_DEV, strerror(errno));
		return 1;
	}

	/* The ids are the ioctl's return value, not written through a pointer. */
	chipid = ioctl(fd, COMBO_IOCTL_GET_SOC_CHIP_ID, 0);
	if (chipid <= 0) {
		fprintf(stderr, "mtk-wmt-init: no combo chip in the SoC (%d)\n",
			chipid);
		close(fd);
		return 1;
	}

	if (ioctl(fd, COMBO_IOCTL_SET_CHIP_ID, chipid) < 0) {
		fprintf(stderr, "mtk-wmt-init: SET_CHIP_ID 0x%04x: %s\n",
			(unsigned int)chipid, strerror(errno));
		close(fd);
		return 1;
	}

	/* Unregister the SDIO driver that looks for an external chip at boot. The
	 * init registers one of the same name, and fails with -EBUSY after
	 * bringing half of the drivers up if this one is still there. */
	if (ioctl(fd, COMBO_IOCTL_MODULE_CLEANUP, 0) < 0)
		fprintf(stderr, "mtk-wmt-init: MODULE_CLEANUP: %s\n",
			strerror(errno));

	/* The sum of the drivers' results: 0 is success, and a sum of negative
	 * numbers is not an errno worth decoding. */
	ret = ioctl(fd, COMBO_IOCTL_DO_MODULE_INIT, chipid);
	close(fd);
	if (ret != 0) {
		fprintf(stderr, "mtk-wmt-init: DO_MODULE_INIT 0x%04x failed\n",
			(unsigned int)chipid);
		return 1;
	}

	printf("mtk-wmt-init: combo chip 0x%04x initialised\n",
	       (unsigned int)chipid);
	return 0;
}
