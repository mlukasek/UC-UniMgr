/* Host driver of the TCP client of the mk3b firmware (src/emu_TCP.c, TCPSTATUS 80h .. TCPRECV 86h) on the stub
   of lwIP 1.4.1 (lwip_host.c). tests/fw/run_fwtcp.py builds it with a copy of emu_TCP.c and talks to it through
   stdin/stdout, one command per line; each command prints its events and then "ok". Besides the lwIP commands of
   lwip_host.c (connected, rx, fin, err):
     open <a.b.c.d> <port>   emuTCP_set_addr, emuTCP_set_port, emuTCP_open
     close                   emuTCP_close
     status                  -> status <connected> <state> <received>
     recv <n>                -> recv <hex>         (emuTCP_recv, as TCPRECV)
     send <hex>              emuTCP_send (now) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "lwip_host.h"
#include "emu_TCP.h"

int main(void)
{
	static char line[1 << 16];
	setvbuf(stdout, NULL, _IOFBF, 1 << 20);
	emuTCP_init();
	while (fgets(line, sizeof(line), stdin)) {
		char *cmd = strtok(line, " \r\n"), *arg = strtok(NULL, "\r\n");
		if (!cmd) continue;
		if (lwip_cmd(cmd, arg)) {}
		else if (!strcmp(cmd, "open")) {
			unsigned a = 0, b = 0, c = 0, d = 0, port = 0, ip;
			sscanf(arg ? arg : "", "%u.%u.%u.%u %u", &a, &b, &c, &d, &port);
			ip = a | (b << 8) | (c << 16) | (d << 24);
			emuTCP_set_addr(&ip);
			emuTCP_set_port((unsigned short)port);
			emuTCP_open();
		}
		else if (!strcmp(cmd, "close")) emuTCP_close();
		else if (!strcmp(cmd, "status")) printf("status %d %u %d\n", emuTCP_connected(), emuTCP_state(), emuTCP_received());
		else if (!strcmp(cmd, "recv")) {
			static unsigned char buf[4096];
			int i, n = emuTCP_recv(buf, arg ? atoi(arg) : 0);
			printf("recv ");
			for (i = 0; i < n; i++) printf("%02x", buf[i]);
			printf("\n");
		}
		else if (!strcmp(cmd, "send")) {
			static unsigned char buf[4096];
			int n = unhex(arg ? arg : "", buf, sizeof(buf));
			emuTCP_send(buf, n, 1);
		}
		else printf("BUG unknown command %s\n", cmd);
		printf("ok\n");
		fflush(stdout);
	}
	return 0;
}
