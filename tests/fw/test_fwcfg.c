/* Host test of the GETCONFIG/SETCONFIG block of ..\unicard-mk3b\src\emu_MZFREPO.c (cfg_block.c is cut out of it
 * by run_fwcfg.py) with stubs of FatFs, lwIP and the repository. */
#include <stdio.h>
#include <string.h>
#include <ctype.h>
#include <stdint.h>
#include <stdbool.h>

typedef unsigned int UINT;
typedef int FRESULT;
enum { FR_OK = 0, FR_DISK_ERR = 1, FR_NO_FILE = 4, FR_NO_PATH = 5, FR_DENIED = 7 };
typedef struct { struct { int fs; } obj; int idx; UINT pos; int write; } FIL;
#define FA_READ 1
#define FA_WRITE 2
#define FA_CREATE_ALWAYS 8
#define DBGPRINTF(...)
#define phsSTART 3
#define phsDONE 0
#define REPO_BUF_SIZE 0x1000
#define UC_ERR_BAD_PARAM 2
#define UC_ERR_BUSY 5
uint8_t REPODISK[REPO_BUF_SIZE * 2];
static uint8_t g_cfg_active;
char *g_param_format;
struct { uint8_t cmd_phase, err_code; FRESULT ff_res; bool sts_err; uint8_t buf_byte[255]; FIL fh; } MZFrepo;
void InputParams(int phase, int b) { (void)phase; (void)b; }
void CloseDir(void) {}
typedef struct { uint32_t addr; } ip_addr_t;
struct { ip_addr_t ip_addr, netmask, gw; int flags; } gnetif = { {0x0A01A8C0}, {0x00FFFFFF}, {0x1401A8C0}, 1 };
#define NETIF_FLAG_LINK_UP 1
ip_addr_t dns_getserver(int n) { ip_addr_t a = { n ? 0 : 0x08080808 }; return a; }
const char *emu_ntp_state(void) { return "OFF"; }
const char *emuCLOUD_health(void) { return "OK"; }
unsigned char MAC_ADDR[6] = { 0, 0x1C, 0xEE, 1, 2, 3 };
char PHY_ETH_OK = 1;
struct { int version, revision; const char *text; } app_version = { 0, 27, "MZ800" };
uint8_t g_use_dhcp = 0;
static int reloads;
void ETH_reload(void) { reloads++; }
void LwIP_Apply_Config(void) {}

/* files */
static struct { char name[32]; char data[8192]; UINT len; int used; } files[4];
static int ffind(const char *n) { for (int i = 0; i < 4; i++) if (files[i].used && !strcmp(files[i].name, n)) return i; return -1; }
FRESULT f_open(FIL *f, const char *n, int mode) {
	int i = ffind(n);
	if (mode & FA_CREATE_ALWAYS) {
		if (i < 0) for (i = 0; i < 4 && files[i].used; i++);
		strcpy(files[i].name, n); files[i].used = 1; files[i].len = 0;
	} else if (i < 0) return FR_NO_FILE;
	f->idx = i; f->pos = 0; f->obj.fs = 1; return FR_OK;
}
UINT f_size(FIL *f) { return files[f->idx].len; }
FRESULT f_read(FIL *f, void *b, UINT n, UINT *br) { UINT k = files[f->idx].len - f->pos; if (k > n) k = n; memcpy(b, files[f->idx].data + f->pos, k); f->pos += k; *br = k; return FR_OK; }
FRESULT f_write(FIL *f, const void *b, UINT n, UINT *bw) { memcpy(files[f->idx].data + f->pos, b, n); f->pos += n; files[f->idx].len = f->pos; *bw = n; return FR_OK; }
FRESULT f_close(FIL *f) { f->obj.fs = 0; return FR_OK; }
FRESULT f_unlink(const char *n) { int i = ffind(n); if (i < 0) return FR_NO_FILE; files[i].used = 0; return FR_OK; }
FRESULT f_rename(const char *a, const char *b) { int i = ffind(a); if (i < 0) return FR_NO_FILE; if (ffind(b) >= 0) return 8; strcpy(files[i].name, b); return FR_OK; }
FRESULT f_mkdir(const char *n) { (void)n; return FR_OK; }
static void put(const char *n, const char *d) { int i = ffind(n); if (i < 0) for (i = 0; files[i].used; i++); strcpy(files[i].name, n); files[i].used = 1; strcpy(files[i].data, d); files[i].len = strlen(d); }
static const char *get(const char *n) { int i = ffind(n); if (i < 0) return "(none)"; files[i].data[files[i].len] = 0; return files[i].data; }

#include "cfg_block.c"

static int fails;
static void expect(const char *what, const char *got, const char *want) {
	if (strcmp(got, want)) { printf("FAIL %s\n  got:  [%s]\n  want: [%s]\n", what, got, want); fails++; }
	else printf("ok   %s\n", what);
}
static void getconfig(const char *sec, char *out) {
	strcpy((char *)MZFrepo.buf_byte, sec);
	do_cmdGETCONFIG(5);
	out[0] = 0;
	while (g_cfg_active) {
		char rec[80];
		for (int i = 0; i < 80; i++) { rec[i] = *g_cfg_ptr++; if (0 == --g_cfg_count) { cfg_next(); if (i < 79) { printf("FAIL short record\n"); fails++; break; } } }
		strcat(out, rec); strcat(out, "="); strcat(out, rec + 16); strcat(out, "|");
	}
}
static void setconfig(const char *s, const char *k, const char *v) {
	char *p = (char *)MZFrepo.buf_byte;
	strcpy(p, s); p += strlen(p) + 1; strcpy(p, k); p += strlen(p) + 1; strcpy(p, v);
	MZFrepo.err_code = 0; MZFrepo.ff_res = 0; MZFrepo.sts_err = true;
	do_cmdSETCONFIG(5);
}

int main(void) {
	char out[2048];
	put("/unicard/network.cfg", "; net\r\nIPADDR = 10.0.0.5 ; static\r\nFTP_NAME=mz\r\n[NETWORK]\r\nGATEWAY=10.0.0.1\r\n");
	put("/unicard/unicard.cfg", "[MZ]\nvga = 1\n[mz800]\nBorder=5\nQD_CHANGE\n[ bad\nUART=9600\n");
	getconfig("network", out); expect("GETCONFIG NETWORK", out, "IPADDR=10.0.0.5|FTP_NAME=mz|GATEWAY=10.0.0.1|");
	getconfig("MZ800", out); expect("GETCONFIG MZ800", out, "BORDER=5|QD_CHANGE=|");
	getconfig("NOTHING", out); expect("GETCONFIG unknown", out, "");
	getconfig("STATUS", out);
	expect("GETCONFIG STATUS", out, "IPADDR=192.168.1.10|NETMASK=255.255.255.0|GATEWAY=192.168.1.20|DNSADDR=8.8.8.8|"
	       "DNSADDR2=0.0.0.0|HWADDR=00:1C:EE:01:02:03|LINK=1|DHCP=0|VERSION=MZ800 v0.27|NTP=OFF|CLOUD=OK|");
	setconfig("NETWORK", "ipaddr", "10.0.0.6");
	printf("%s SETCONFIG NETWORK reloads the network\n", reloads == 1 ? "ok  " : "FAIL"); fails += reloads != 1;
	expect("SETCONFIG replace", get("/unicard/network.cfg"), "; net\r\nIPADDR=10.0.0.6\r\nFTP_NAME=mz\r\n[NETWORK]\r\nGATEWAY=10.0.0.1\r\n");
	setconfig("NETWORK", "FTP_NAME", "");
	expect("SETCONFIG delete", get("/unicard/network.cfg"), "; net\r\nIPADDR=10.0.0.6\r\n[NETWORK]\r\nGATEWAY=10.0.0.1\r\n");
	setconfig("NETWORK", "DHCP", "1");
	expect("SETCONFIG add at the end of the (first) section", get("/unicard/network.cfg"), "; net\r\nIPADDR=10.0.0.6\r\nDHCP=1\r\n[NETWORK]\r\nGATEWAY=10.0.0.1\r\n");
	int r0 = reloads;
	setconfig("MZ", "UART", "1200");
	printf("%s SETCONFIG MZ does not reload the network\n", reloads == r0 ? "ok  " : "FAIL"); fails += reloads != r0;
	expect("SETCONFIG add before the next section", get("/unicard/unicard.cfg"), "[MZ]\nvga = 1\nUART=1200\n[mz800]\nBorder=5\nQD_CHANGE\n[ bad\nUART=9600\n");
	setconfig("MZ1500", "VGA", "2");
	expect("SETCONFIG new section", get("/unicard/unicard.cfg"), "[MZ]\nvga = 1\nUART=1200\n[mz800]\nBorder=5\nQD_CHANGE\n[ bad\nUART=9600\n[MZ1500]\nVGA=2\n");
	setconfig("STATUS", "IPADDR", "1"); printf("%s SETCONFIG STATUS = %d\n", MZFrepo.err_code == 2 ? "ok  " : "FAIL", MZFrepo.err_code); fails += MZFrepo.err_code != 2;
	setconfig("NETWORK", "", "1"); printf("%s SETCONFIG empty key = %d\n", MZFrepo.err_code == 2 ? "ok  " : "FAIL", MZFrepo.err_code); fails += MZFrepo.err_code != 2;
	for (int i = 0; i < 4; i++) files[i].used = 0;
	setconfig("NETWORK", "IPADDR", "1.2.3.4");
	expect("SETCONFIG without a file", get("/unicard/network.cfg"), "IPADDR=1.2.3.4\n");
	expect("no tmp left", get("/unicard/network.tmp"), "(none)");
	printf("%d failed\n", fails);
	return fails != 0;
}
