// bt-public-addr <index> <aa:bb:cc:dd:ee:ff>: set the public address of an unconfigured controller (BlueZ mgmt API).
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>

struct sockaddr_hci { uint16_t family, dev, channel; };

int main(int argc, char **argv)
{
	unsigned int b[6];
	uint8_t m[12] = { 0x39, 0 }, r[512];	/* MGMT_OP_SET_PUBLIC_ADDRESS */
	struct sockaddr_hci a = { 31 /* AF_BLUETOOTH */, 0xffff, 3 /* HCI_CHANNEL_CONTROL */ };
	struct timeval tv = { 3, 0 };
	int i, n, fd, idx;

	if (argc != 3 || sscanf(argv[2], "%x:%x:%x:%x:%x:%x", b, b + 1, b + 2, b + 3, b + 4, b + 5) != 6)
		return 2;
	idx = atoi(argv[1]);
	m[2] = idx; m[3] = idx >> 8; m[4] = 6;
	for (i = 0; i < 6; i++)
		m[6 + i] = b[5 - i];
	fd = socket(31, SOCK_RAW | SOCK_CLOEXEC, 1 /* BTPROTO_HCI */);
	if (fd < 0 || bind(fd, (void *)&a, sizeof(a)) < 0) { perror("mgmt"); return 1; }
	setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
	if (write(fd, m, sizeof(m)) != sizeof(m)) { perror("write"); return 1; }
	while ((n = read(fd, r, sizeof(r))) > 0) {
		int ev = r[0] | r[1] << 8;

		/* command complete (1) / status (2) for our opcode */
		if ((ev == 1 || ev == 2) && n >= 9 && r[6] == 0x39) {
			printf("status %u\n", r[8]);
			return r[8] != 0;
		}
	}
	perror("read");
	return 1;
}
