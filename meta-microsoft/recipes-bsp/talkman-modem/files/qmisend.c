// SPDX-License-Identifier: GPL-3.0-or-later
/* qmisend <node> <port> <msg hex> [tlv hex]: one QMI request over QRTR; prints the result code only. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <poll.h>
#include <sys/socket.h>
#include <linux/qrtr.h>

int main(int argc, char **argv)
{
	uint8_t b[2048] = { 0, 1, 0 };
	struct sockaddr_qrtr to = { .sq_family = AF_QIPCRTR };
	struct pollfd pf = { .events = POLLIN };
	uint16_t id, len = 0;
	unsigned int x;
	int n;

	if (argc < 4)
		return 1;
	to.sq_node = atoi(argv[1]);
	to.sq_port = atoi(argv[2]);
	id = strtoul(argv[3], 0, 16);
	if (argc > 4)
		for (; sscanf(argv[4] + 2 * len, "%2x", &x) == 1; len++)
			b[7 + len] = x;
	memcpy(b + 3, &id, 2);
	memcpy(b + 5, &len, 2);
	pf.fd = socket(AF_QIPCRTR, SOCK_DGRAM, 0);
	if (pf.fd < 0 || sendto(pf.fd, b, 7 + len, 0, (void *)&to, sizeof(to)) < 0) {
		perror("send");
		return 1;
	}
	while (poll(&pf, 1, 5000) > 0) {
		n = recv(pf.fd, b, sizeof(b), 0);
		if (n >= 14 && b[0] == 2) {
			printf("result %u error %u\n", b[10] | b[11] << 8, b[12] | b[13] << 8);
			return b[10] | b[11];
		}
	}
	printf("no answer\n");
	return 1;
}
