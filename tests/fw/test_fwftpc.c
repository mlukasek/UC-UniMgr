/* Host driver of the FTP client of the mk3b firmware (src/emu_FTPC.c, the volume ftp:) with emu_CLOUD.c (whose
   listing buffer it borrows) on stubs of lwIP 1.4.1 (lwip_host.c) and FatFs (files in memory).

   tests/fw/run_fwftpc.py builds it and talks to it through stdin/stdout, one command per line; each command prints
   its events and then "ok". Besides the lwIP commands of lwip_host.c:
     init | poll | cancel
     cfg <hex>            /unicard/ftp.cfg (nocfg: no such file)
     avail, busy          -> avail <n>, busy <n>
     list <path>, get <path>, put <path>|<hex>, mkd <path>, dele <path>, ren <path>|<path2>   -> ret <n>
     cloudlist <path>     -> ret <n>                  (emuCLOUD_list: busy while FTP runs)
     result               -> result <n> [<fresult>]
     percent              -> percent <n>
     text                 -> text <hex>               (the FILELIST text of the last listing)
     file                 -> file <hex>               (the downloaded file)
     wfail <fresult>      f_write fails from now on;  room <n>: f_write writes n bytes in all, then less
     rfail <fresult>      f_read of the upload fails from now on */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "lwip_host.h"
#include "emu_CLOUD.h"
#include "emu_FTPC.h"

static unsigned char filedata[1 << 20], updata[1 << 20], cfgdata[4096];
static UINT cfg_len;
static int cfg_there;
static FIL fil, upfil;
static FRESULT rfail = FR_OK;

FRESULT f_open(FIL *fp, const char *path, unsigned char mode)
{
	(void)mode;
	if (strcmp(path, "/unicard/ftp.cfg")) { printf("BUG f_open %s\n", path); return FR_NO_FILE; }
	if (!cfg_there) return FR_NO_FILE;
	memset(fp, 0, sizeof(*fp));
	fp->data = cfgdata;
	fp->len = cfg_len;
	return FR_OK;
}

FRESULT f_close(FIL *fp) { (void)fp; return FR_OK; }

FRESULT f_read(FIL *fp, void *buff, UINT btr, UINT *br)
{
	UINT n = btr;
	*br = 0;
	if ((fp == &upfil) && (rfail != FR_OK)) return rfail;
	if (fp->pos + n > fp->len) n = fp->len - fp->pos;
	memcpy(buff, fp->data + fp->pos, n);
	fp->pos += n;
	*br = n;
	return FR_OK;
}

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
	static char line[1 << 21];
	setvbuf(stdout, NULL, _IOFBF, 1 << 20);
	emuCLOUD_init();
	emuFTPC_init();
	while (fgets(line, sizeof(line), stdin)) {
		char *cmd = strtok(line, " \r\n"), *arg = strtok(NULL, "\r\n"), *arg2 = NULL;
		if (!cmd) continue;
		if (arg && (arg2 = strchr(arg, '|')) != NULL) *arg2++ = 0;
		if (lwip_cmd(cmd, arg)) {}
		else if (!strcmp(cmd, "init")) { emuCLOUD_init(); emuFTPC_init(); }
		else if (!strcmp(cmd, "poll")) { emuCLOUD_poll(); emuFTPC_poll(); }
		else if (!strcmp(cmd, "cancel")) emuFTPC_cancel();
		else if (!strcmp(cmd, "cfg")) { cfg_len = (UINT)unhex(arg ? arg : "", cfgdata, sizeof(cfgdata)); cfg_there = 1; }
		else if (!strcmp(cmd, "nocfg")) cfg_there = 0;
		else if (!strcmp(cmd, "avail")) printf("avail %d\n", emuFTPC_available());
		else if (!strcmp(cmd, "busy")) printf("busy %d\n", emuFTPC_busy());
		else if (!strcmp(cmd, "list")) printf("ret %d\n", emuFTPC_list(arg ? arg : ""));
		else if (!strcmp(cmd, "cloudlist")) printf("ret %d\n", emuCLOUD_list(arg ? arg : ""));
		else if (!strcmp(cmd, "get")) {
			memset(&fil, 0, sizeof(fil));
			fil.data = filedata;
			fil.cap = sizeof(filedata);
			fil.room = sizeof(filedata);
			printf("ret %d\n", emuFTPC_get(arg ? arg : "", &fil));
		}
		else if (!strcmp(cmd, "put")) {
			memset(&upfil, 0, sizeof(upfil));
			upfil.data = updata;
			upfil.len = (UINT)unhex(arg2 ? arg2 : "", updata, sizeof(updata));
			rfail = FR_OK;
			printf("ret %d\n", emuFTPC_put(arg ? arg : "", &upfil));
		}
		else if (!strcmp(cmd, "mkd")) printf("ret %d\n", emuFTPC_cmd(FTPC_MKD, arg ? arg : "", NULL));
		else if (!strcmp(cmd, "dele")) printf("ret %d\n", emuFTPC_cmd(FTPC_DELE, arg ? arg : "", NULL));
		else if (!strcmp(cmd, "ren")) printf("ret %d\n", emuFTPC_cmd(FTPC_REN, arg ? arg : "", arg2 ? arg2 : ""));
		else if (!strcmp(cmd, "wfail")) fil.fail = (FRESULT)atoi(arg);
		else if (!strcmp(cmd, "room")) fil.room = (UINT)atoi(arg);
		else if (!strcmp(cmd, "rfail")) rfail = (FRESULT)atoi(arg);
		else if (!strcmp(cmd, "result")) {
			int r = emuFTPC_result();
			if (r == CLOUD_ERR_FS) printf("result %d %d\n", r, emuFTPC_fresult());
			else printf("result %d\n", r);
		}
		else if (!strcmp(cmd, "percent")) printf("percent %u\n", emuFTPC_percent());
		else if (!strcmp(cmd, "text")) {
			uint16_t n;
			const char *t = emuFTPC_list_text(&n);
			hexout("text", (const unsigned char *)t, n);
		}
		else if (!strcmp(cmd, "file")) hexout("file", fil.data, fil.len);
		else printf("BUG unknown command %s\n", cmd);
		printf("ok\n");
		fflush(stdout);
	}
	return 0;
}
