/* Host driver of the NET relay client of the mk3b firmware (src/emu_NET.c) on a stub of lwIP 1.4.1
   (lwip_host.c).

   tests/fw/run_fwnet.py builds it with a copy of emu_NET.c and talks to it through stdin/stdout, one command per
   line; each command prints its events and then "ok". Besides the lwIP commands of lwip_host.c:
     init | defaults | reset | host <name> | addr <a.b.c.d> | port <n> | poll
     exec <cmd> [<param hex>]      -> ret <n> <out hex>        (emuNET_exec)
     async                         -> async <n> <out hex>      (emuNET_async_poll) */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "lwip_host.h"
#include "emu_NET.h"

int main(void)
{
	char line[16384];
	setvbuf(stdout, NULL, _IOFBF, 1 << 16);
	emuNET_init();
	while (fgets(line, sizeof(line), stdin)) {
		char *cmd = strtok(line, " \r\n"), *arg = strtok(NULL, " \r\n"), *arg2 = strtok(NULL, " \r\n");
		if (!cmd) continue;
		if (lwip_cmd(cmd, arg)) {}
		else if (!strcmp(cmd, "init")) emuNET_init();
		else if (!strcmp(cmd, "defaults")) emuNET_defaults();
		else if (!strcmp(cmd, "reset")) emuNET_reset();
		else if (!strcmp(cmd, "host")) emuNET_set_relay_host(arg ? arg : "");
		else if (!strcmp(cmd, "addr")) {
			unsigned a = 0, b = 0, c = 0, d = 0;
			unsigned int ip;
			sscanf(arg, "%u.%u.%u.%u", &a, &b, &c, &d);
			ip = a | (b << 8) | (c << 16) | (d << 24);
			emuNET_set_relay_addr(&ip);
		}
		else if (!strcmp(cmd, "port")) emuNET_set_relay_port((unsigned short)atoi(arg));
		else if (!strcmp(cmd, "poll")) emuNET_poll();
		else if (!strcmp(cmd, "exec") || !strcmp(cmd, "async")) {
			uint8_t p[64], out[64];
			int out_len = 0, r, i;
			memset(p, 0, sizeof(p));
			if (!strcmp(cmd, "exec")) {
				if (arg2) unhex(arg2, p, sizeof(p));
				r = emuNET_exec((uint8_t)strtol(arg, NULL, 16), p, out, &out_len);
				printf("ret %d ", r);
			} else {
				r = emuNET_async_poll(out, &out_len);
				printf("async %d ", r);
			}
			for (i = 0; i < out_len; i++) printf("%02x", out[i]);
			printf("\n");
		}
		else printf("BUG unknown command %s\n", cmd);
		printf("ok\n");
		fflush(stdout);
	}
	return 0;
}
