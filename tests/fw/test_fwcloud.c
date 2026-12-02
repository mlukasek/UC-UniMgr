/* Host driver of the cloud client of the mk3b firmware (src/emu_CLOUD.c) on stubs of lwIP 1.4.1 (lwip_host.c)
   and FatFs (stub/ff.h, the file in memory).

   tests/fw/run_fwcloud.py builds it with a copy of emu_CLOUD.c and talks to it through stdin/stdout, one command
   per line; each command prints its events and then "ok". Besides the lwIP commands of lwip_host.c:
     init | host <name> | poll | cancel
     list <path>          -> ret <n>                  (emuCLOUD_list)
     get <path>           -> ret <n>                  (emuCLOUD_get into the memory file)
     result               -> result <n> [<fresult>]   (emuCLOUD_result)
     percent              -> percent <n>
     text                 -> text <hex>               (the FILELIST text of the last listing)
     file                 -> file <hex>               (the downloaded file)
     wfail <fresult>      f_write fails from now on;  room <n>: f_write writes n bytes in all, then less */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "lwip_host.h"
#include "emu_CLOUD.h"

static unsigned char filedata[1 << 20];
static FIL fil;

int emuFTPC_busy(void) { return 0; }	/* (the FTP client: tests/fw/run_fwftpc.py) */

FRESULT f_write(FIL *fp, const void *buff, UINT btw, UINT *bw)
{
	UINT n = btw;
	*bw = 0;
	if (fp != &fil) { printf("BUG f_write on an unknown FIL\n"); return FR_INT_ERR; }
	if (fp->fail != FR_OK) return fp->fail;
	if (fp->len + n > fp->room) n = fp->room - fp->len;
	if (fp->len + n > fp->cap) { printf("BUG file too big for the test\n"); return FR_INT_ERR; }
	memcpy(fp->data + fp->len, buff, n);
	fp->len += n;
	*bw = n;
	return FR_OK;
}

static void hexout(const char *tag, const unsigned char *d, unsigned n)
{
	unsigned i;
	printf("%s ", tag);
	for (i = 0; i < n; i++) printf("%02x", d[i]);
	printf("\n");
}

int main(void)
{
	static char line[1 << 16];
	setvbuf(stdout, NULL, _IOFBF, 1 << 20);
	emuCLOUD_init();
	while (fgets(line, sizeof(line), stdin)) {
		char *cmd = strtok(line, " \r\n"), *arg = strtok(NULL, "\r\n");
		if (!cmd) continue;
		if (lwip_cmd(cmd, arg)) {}
		else if (!strcmp(cmd, "init")) emuCLOUD_init();
		else if (!strcmp(cmd, "host")) emuCLOUD_set_host(arg ? arg : "");
		else if (!strcmp(cmd, "poll")) emuCLOUD_poll();
		else if (!strcmp(cmd, "cancel")) emuCLOUD_cancel();
		else if (!strcmp(cmd, "list")) printf("ret %d\n", emuCLOUD_list(arg ? arg : ""));
		else if (!strcmp(cmd, "get")) {
			memset(&fil, 0, sizeof(fil));
			fil.data = filedata;
			fil.cap = sizeof(filedata);
			fil.room = sizeof(filedata);
			printf("ret %d\n", emuCLOUD_get(arg ? arg : "", &fil));
		}
		else if (!strcmp(cmd, "wfail")) fil.fail = (FRESULT)atoi(arg);
		else if (!strcmp(cmd, "room")) fil.room = (UINT)atoi(arg);
		else if (!strcmp(cmd, "result")) {
			int r = emuCLOUD_result();
			if (r == CLOUD_ERR_FS) printf("result %d %d\n", r, emuCLOUD_fresult());
			else printf("result %d\n", r);
		}
		else if (!strcmp(cmd, "percent")) printf("percent %u\n", emuCLOUD_percent());
		else if (!strcmp(cmd, "health")) printf("health %s\n", emuCLOUD_health());
		else if (!strcmp(cmd, "text")) {
			uint16_t n;
			const char *t = emuCLOUD_list_text(&n);
			hexout("text", (const unsigned char *)t, n);
		}
		else if (!strcmp(cmd, "file")) hexout("file", fil.data, fil.len);
		else printf("BUG unknown command %s\n", cmd);
		printf("ok\n");
		fflush(stdout);
	}
	return 0;
}
