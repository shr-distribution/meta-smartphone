// SPDX-License-Identifier: GPL-3.0-or-later
// qmuxcmd: one raw QMI request over a QMUX control port (e.g. /dev/wwan0qmi0), for the steps of the modem bring-up
// that libqmi's qmicli has no command for.
//
//   qmuxcmd <port> <service> <message> [<tlv type>:<hex value>]...     service decimal, the rest hex
//   qmuxcmd <port> provision                                          activate the primary GW provisioning session
//                                                                     on the first USIM application (UIM 0x0038)
//
// Prints the response TLVs ("  tlv 0xNN len L: xx xx ...") and exits with the QMI error code (0 = success).
// Every reply this reads is taken from the other users of the port (oFono): while oFono runs, use qrtrcmd.
// With QMUXCMD_IND=<seconds> set, it then waits that long for the indication with the same message id (the answer of
// services such as PDC, which only acknowledge the request) and prints its TLVs after a line "indication".
#include <fcntl.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static int fd;
static uint16_t txn;
static uint8_t rb[8192];
static int rn;

/* Offset of the first TLV of the message in rb */
static int tlv_start(void)
{
	return 6 + (rb[4] ? 3 : 2) + 4;
}

static const uint8_t *tlv(int type, int *len)
{
	int end = tlv_start() - 2 + 2 + (rb[tlv_start() - 2] | rb[tlv_start() - 1] << 8);

	for (int p = tlv_start(); p + 3 <= rn && p + 3 <= end;) {
		int l = rb[p + 1] | rb[p + 2] << 8;

		if (rb[p] == type) {
			*len = l;
			return rb + p + 3;
		}
		p += 3 + l;
	}
	return NULL;
}

static int request(int svc, int cid, int msg, const uint8_t *tlvs, int tlen, int secs)
{
	uint8_t b[2048];
	int n = 0;
	uint16_t id = ++txn;

	if (svc == 0)
		id &= 0xff;
	if (!id)
		id = txn = 1;
	if (tlen > (int)sizeof(b) - 16)
		return -1;

	b[n++] = 1; n += 2; b[n++] = 0; b[n++] = svc; b[n++] = cid;
	b[n++] = 0;
	b[n++] = id;
	if (svc)
		b[n++] = id >> 8;
	b[n++] = msg; b[n++] = msg >> 8;
	b[n++] = tlen; b[n++] = tlen >> 8;
	memcpy(b + n, tlvs, tlen);
	n += tlen;
	b[1] = n - 1; b[2] = (n - 1) >> 8;

	if (write(fd, b, n) != n) {
		perror("write");
		return -1;
	}

	for (;;) {
		struct pollfd p = { fd, POLLIN, 0 };

		if (poll(&p, 1, secs * 1000) <= 0) {
			fprintf(stderr, "service %x message %04x: no response\n", svc, msg);
			return -1;
		}
		rn = read(fd, rb, sizeof(rb));
		if (rn < 13 || rb[4] != svc)
			continue;
		if (svc && (rb[5] != cid || !(rb[6] & 2) || (rb[7] | rb[8] << 8) != id))
			continue;
		if (!svc && (!(rb[6] & 1) || rb[7] != id))
			continue;
		break;
	}

	int l;
	const uint8_t *r = tlv(2, &l);

	if (!r || l < 4)
		return -1;
	return r[0] ? (r[2] | r[3] << 8) : 0;
}

/* An indication of message msg for client cid (or broadcast), within secs: 1 with it in rb */
static int wait_indication(int svc, int cid, int msg, int secs)
{
	time_t deadline = time(NULL) + secs;

	/* Everything read here is taken from the port's other users (oFono): keep it short */
	for (;;) {
		struct pollfd p = { fd, POLLIN, 0 };
		int left = deadline - time(NULL);

		if (left <= 0 || poll(&p, 1, left * 1000) <= 0) {
			fprintf(stderr, "service %x message %04x: no indication\n", svc, msg);
			return 0;
		}
		rn = read(fd, rb, sizeof(rb));
		if (rn < 13 || rb[4] != svc || !(rb[6] & 4) || (rb[5] != cid && rb[5] != 0xff))
			continue;
		if ((rb[9] | rb[10] << 8) == msg)
			return 1;
	}
}

static int get_client(int svc)
{
	uint8_t t[] = { 1, 1, 0, svc };
	int l;

	if (request(0, 0, 0x22, t, sizeof(t), 10))
		return -1;

	const uint8_t *r = tlv(1, &l);

	return r && l >= 2 ? r[1] : -1;
}

static void release_client(int svc, int cid)
{
	uint8_t t[] = { 1, 2, 0, svc, cid };

	request(0, 0, 0x23, t, sizeof(t), 5);
}

static void print_tlvs(void)
{
	int end = tlv_start() + (rb[tlv_start() - 2] | rb[tlv_start() - 1] << 8);

	for (int p = tlv_start(); p + 3 <= rn && p + 3 <= end;) {
		int l = rb[p + 1] | rb[p + 2] << 8;

		printf("  tlv 0x%02x len %d:", rb[p], l);
		for (int i = 0; i < l && p + 3 + i < rn; i++)
			printf(" %02x", rb[p + 3 + i]);
		putchar('\n');
		p += 3 + l;
	}
}

/* The first USIM application in the card status (UIM 0x002f TLV 0x10): provisioning session for it */
static int provision(int cid)
{
	int e = request(11, cid, 0x002f, NULL, 0, 10), l;

	if (e)
		return e;

	const uint8_t *d = tlv(0x10, &l);

	if (!d || l < 9)
		return -1;

	int i = 8, slots = d[i++];

	for (int sl = 0; sl < slots && i < l; sl++) {
		i += 5;
		int napps = d[i++];

		for (int a = 0; a < napps && i + 7 <= l; a++) {
			int type = d[i], state = d[i + 1], alen = d[i + 6];
			const uint8_t *aid = d + i + 7;

			if (i + 7 + alen > l || alen > 32)
				return -1;
			if (type == 2) {
				uint8_t t[64];
				int n = 0;

				t[n++] = 0x01; t[n++] = 2; t[n++] = 0; t[n++] = 0x00; t[n++] = 0x01;
				t[n++] = 0x10; t[n++] = 2 + alen; t[n++] = 0; t[n++] = sl + 1; t[n++] = alen;
				memcpy(t + n, aid, alen);
				n += alen;
				printf("USIM application in slot %d, state %d\n", sl + 1, state);
				return request(11, cid, 0x0038, t, n, 10);
			}
			i += 7 + alen + 7;
		}
	}
	fprintf(stderr, "no USIM application\n");
	return -1;
}

int main(int argc, char **argv)
{
	uint8_t t[2048];
	int n = 0, svc, msg, cid, e;

	if (argc < 3 || (argc < 4 && strcmp(argv[2], "provision"))) {
		fprintf(stderr, "usage: qmuxcmd <port> <service> <message> [<type>:<hex value>]...\n"
				"       qmuxcmd <port> provision\n");
		return 2;
	}

	fd = open(argv[1], O_RDWR);
	if (fd < 0) {
		perror(argv[1]);
		return 1;
	}

	if (!strcmp(argv[2], "provision")) {
		cid = get_client(11);
		if (cid < 0)
			return 1;
		e = provision(cid);
		print_tlvs();
		release_client(11, cid);
		return e < 0 ? 1 : e;
	}

	svc = strtoul(argv[2], NULL, 10);
	msg = strtoul(argv[3], NULL, 16);
	for (int i = 4; i < argc; i++) {
		const char *h = strchr(argv[i], ':');
		int len;

		if (!h || strlen(h + 1) % 2) {
			fprintf(stderr, "bad TLV %s\n", argv[i]);
			return 2;
		}
		len = strlen(h + 1) / 2;
		if (n + 3 + len > (int)sizeof(t))
			return 2;
		t[n++] = strtoul(argv[i], NULL, 16);
		t[n++] = len; t[n++] = len >> 8;
		for (int k = 0; k < len; k++) {
			unsigned v;

			sscanf(h + 1 + 2 * k, "%2x", &v);
			t[n++] = v;
		}
	}

	cid = get_client(svc);
	if (cid < 0)
		return 1;
	e = request(svc, cid, msg, t, n, 30);
	print_tlvs();
	if (!e && getenv("QMUXCMD_IND") && wait_indication(svc, cid, msg, atoi(getenv("QMUXCMD_IND")))) {
		puts("indication");
		print_tlvs();
	}
	release_client(svc, cid);
	return e < 0 ? 1 : e;
}
