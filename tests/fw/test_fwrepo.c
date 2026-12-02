/* Host test of the file cache of the mk3b firmware (emu_MZFREPO.c), see run_fwrepo.py. The cache (cut out of the
 * firmware: repo_block.c) works on the firmware's FatFs (ff.c, ffconf.h with f_mkfs) and a FAT volume in memory
 * (disk_* below, with the writes failing on demand). The main loop is drain(): the pre-read event. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <stdbool.h>
#include "ff.h"
#include "diskio.h"

#define SECTION_DATA
#define DBGPRINTF(...) do { } while (0)
#define EVENT_REPO_PREREAD 5

static unsigned g_events;
static unsigned peek_event(void) { return g_events; }
static void set_event(int e) { g_events |= 1u << e; }
static void reset_event(int e) { g_events &= ~(1u << e); }

#include "repo_block.c"

#ifdef REPO_SIZE_FIELD
#define LOGICAL_SIZE() (MZFrepo.size)
#else
#define LOGICAL_SIZE() (MZFrepo.fh.obj.objsize)
#endif

/* ---- the volume in memory: 8 MB; fail_after >= 0: that many writes go through, the rest fail ---- */
#define SECTORS 16384
static BYTE disk[SECTORS * 512];
static int fail_after = -1;
static int writes;

DSTATUS disk_initialize(BYTE p) { (void)p; return 0; }
DSTATUS disk_status(BYTE p) { (void)p; return 0; }
DRESULT disk_read(BYTE p, BYTE *b, DWORD s, UINT c)
{
	(void)p;
	if (s + c > SECTORS) return RES_PARERR;
	memcpy(b, disk + (size_t)s * 512, (size_t)c * 512);
	return RES_OK;
}
DRESULT disk_write(BYTE p, const BYTE *b, DWORD s, UINT c)
{
	(void)p;
	if (fail_after >= 0 && writes >= fail_after) return RES_ERROR;
	writes++;
	if (s + c > SECTORS) return RES_PARERR;
	memcpy(disk + (size_t)s * 512, b, (size_t)c * 512);
	return RES_OK;
}
DRESULT disk_ioctl(BYTE p, BYTE cmd, void *buff)
{
	(void)p;
	switch (cmd) {
	case CTRL_SYNC: return RES_OK;
	case GET_SECTOR_COUNT: *(DWORD *)buff = SECTORS; return RES_OK;
	case GET_SECTOR_SIZE: *(WORD *)buff = 512; return RES_OK;
	case GET_BLOCK_SIZE: *(DWORD *)buff = 1; return RES_OK;
	}
	return RES_PARERR;
}
DWORD get_fattime(void) { return ((DWORD)(2026 - 1980) << 25) | (11u << 21) | (15u << 16); }

/* ---- checks ---- */
static int checks, failed;
#define CHECK(c, ...) do { checks++; if (c) printf("ok   "); else { failed++; printf("FAIL "); } \
	printf(__VA_ARGS__); printf("\n"); } while (0)

static FATFS fs;

static void fresh(void)
{
	static BYTE work[4096];
	fail_after = -1;
	f_mount(0, "", 0);
	memset(disk, 0, sizeof disk);
	if (f_mkfs("", FM_FAT | FM_SFD, 0, work, sizeof work) != FR_OK) { printf("BUG mkfs\n"); exit(2); }
	f_mount(&fs, "", 1);
	memset(&MZFrepo, 0, sizeof MZFrepo);
}

/* remount: nothing of the firmware's FatFs state kept, the volume as on the card after power-on */
static void remount(void)
{
	fail_after = -1;
	f_mount(0, "", 0);
	f_mount(&fs, "", 1);
}

static void drain(void)	/* the main loop: the pre-read event */
{
	if (g_events & (1u << EVENT_REPO_PREREAD)) {
		emu_MZFREPO_preread();
		reset_event(EVENT_REPO_PREREAD);
	}
}

static int r_open(const char *path, BYTE mode)	/* OPEN (do_cmdOPEN closes the previous file first) */
{
	do_cmdCLOSE();
	MZFrepo.file_mode = mode;
	open_file(path);
	return MZFrepo.ff_res;
}

static int r_write(const void *data, unsigned n)	/* the data port, byte by byte. Out: the first error */
{
	const BYTE *p = data;
	int err = FR_OK;
	while (n--) {
		MZFrepo.ff_res = repo_write1(*p++);
		if (MZFrepo.ff_res != FR_OK && err == FR_OK) err = MZFrepo.ff_res;
		drain();
	}
	return err;
}

static int r_read(void *data, unsigned n)
{
	BYTE *p = data;
	int err = FR_OK;
	while (n--) {
		MZFrepo.ff_res = repo_read1(p++);
		if (MZFrepo.ff_res != FR_OK && err == FR_OK) err = MZFrepo.ff_res;
		drain();
	}
	return err;
}

static int r_close(void)	/* CLOSE: 0 OK, else the status reports an error */
{
	return do_cmdCLOSE() != RETURN_EMU_OK || MZFrepo.ff_res != FR_OK;
}

/* the file as FatFs reads it after a remount: its size and all of it readable; data (n bytes) the same */
static int readable(const char *path, const void *data, FSIZE_t n, FSIZE_t *size)
{
	FIL f;
	FILINFO fi;
	static BYTE buf[65536];
	UINT br;
	FRESULT st;
	*size = (FSIZE_t)-1;
	st = f_stat(path, &fi);
	if (st == FR_NO_FILE && !data) return 1;	/* its entry never reached the card: no file is consistent too */
	if (st != FR_OK) return 0;
	*size = fi.fsize;
	if (f_open(&f, path, FA_READ) != FR_OK) return 0;
	FRESULT r = f_read(&f, buf, sizeof buf, &br);
	f_close(&f);
	if (r != FR_OK || br != fi.fsize) return 0;
	return !data || (fi.fsize == n && memcmp(buf, data, n) == 0);
}

static void fill_disk(void)	/* the card full: a file over all free clusters */
{
	FIL f;
	static BYTE chunk[4096];
	UINT bw;
	DWORD nfree;
	FATFS *pfs;
	f_open(&f, "fill.bin", FA_WRITE | FA_CREATE_ALWAYS);
	do { f_write(&f, chunk, sizeof chunk, &bw); } while (bw == sizeof chunk);
	f_close(&f);
	f_getfree("", &nfree, &pfs);
	if (nfree) printf("BUG fill: %lu clusters free\n", (unsigned long)nfree);
}

int main(void)
{
	static BYTE big[10000], back[10000];
	const char *host = "telehack.com\r\n";
	FSIZE_t sz;
	int i;

	for (i = 0; i < (int)sizeof big; i++) big[i] = (BYTE)(i * 7 + i / 251);

	/* 1. a new small file (term.cfg) */
	fresh();
	r_open("term.cfg", FA_WRITE | FA_CREATE_ALWAYS);
	r_write(host, 14);
	CHECK(r_close() == 0, "new 14 B file: CLOSE OK");
	remount();
	CHECK(readable("term.cfg", host, 14, &sz), "new 14 B file: readable after power-on, the same (size %lu)",
	      (unsigned long)sz);

	/* 2. overwritten by a shorter one */
	r_open("term.cfg", FA_WRITE | FA_CREATE_ALWAYS);
	r_write("abc\r\n", 5);
	CHECK(r_close() == 0, "overwritten (5 B): CLOSE OK");
	remount();
	CHECK(readable("term.cfg", "abc\r\n", 5, &sz), "overwritten: 5 B, the same (size %lu)", (unsigned long)sz);

	/* 3. 10000 B over three pages of the cache */
	r_open("big.bin", FA_WRITE | FA_CREATE_ALWAYS);
	r_write(big, sizeof big);
	CHECK(LOGICAL_SIZE() == sizeof big, "10000 B written: the size the client sees is 10000 (%lu)",
	      (unsigned long)LOGICAL_SIZE());
	CHECK(r_close() == 0, "10000 B: CLOSE OK");
	remount();
	CHECK(readable("big.bin", big, sizeof big, &sz), "10000 B: readable, the same (size %lu)", (unsigned long)sz);

	/* 4. rewritten in the middle (OPEN existing, read and write, SEEK 5000) */
	r_open("big.bin", FA_READ | FA_WRITE | FA_OPEN_EXISTING);
	MZFrepo.ff_res = emu_REPODISC_seek(5000);
	memset(back, 0x55, 100);
	r_write(back, 100);
	CHECK(r_close() == 0, "rewritten in the middle: CLOSE OK");
	memset(big + 5000, 0x55, 100);
	remount();
	CHECK(readable("big.bin", big, sizeof big, &sz), "rewritten in the middle: 10000 B, the change in place (size %lu)",
	      (unsigned long)sz);

	/* 5. read back in the same session, past the end 00h */
	r_open("rw.bin", FA_READ | FA_WRITE | FA_CREATE_ALWAYS);
	r_write(big, 6000);
	MZFrepo.ff_res = emu_REPODISC_seek(0);
	memset(back, 0xEE, sizeof back);
	r_read(back, 6002);
	CHECK(memcmp(back, big, 6000) == 0 && back[6000] == 0 && back[6001] == 0,
	      "written 6000 B read back in the same session, 00h past the end");
	CHECK(r_close() == 0, "read back: CLOSE OK");
	remount();
	CHECK(readable("rw.bin", big, 6000, &sz), "read back: the file 6000 B (size %lu)", (unsigned long)sz);

	/* 6. the card full: CLOSE reports it, no entry with a size and no data */
	fresh();
	fill_disk();
	r_open("full.cfg", FA_WRITE | FA_CREATE_ALWAYS);
	r_write(host, 14);
	CHECK(r_close() != 0, "the card full: CLOSE reports an error (ff_res %d)", MZFrepo.ff_res);
	remount();
	CHECK(readable("full.cfg", NULL, 0, &sz), "the card full: the file readable after power-on (size %lu, as much as "
	      "it has)", (unsigned long)sz);

	/* 7. the card full in the middle of a big write (a SEEK past a page): the error comes back, the file whole */
	fresh();
	r_open("big.bin", FA_WRITE | FA_CREATE_ALWAYS);	/* (allocated before the card is full) */
	r_write(big, 100);
	do_cmdCLOSE();
	fill_disk();
	r_open("big.bin", FA_READ | FA_WRITE | FA_OPEN_EXISTING);
	MZFrepo.ff_res = emu_REPODISC_seek(100);
	{
		int err = r_write(big + 100, sizeof big - 100);
		int cerr = r_close();
		CHECK(err != FR_OK || cerr != 0, "the card full past the first cluster: the writes or CLOSE report it "
		      "(write %d, close %d)", err, cerr);
	}
	remount();
	CHECK(readable("big.bin", NULL, 0, &sz), "the card full past the first cluster: the file readable (size %lu)",
	      (unsigned long)sz);

	/* 8. SD write errors from CLOSE on (the cache data never reach the card): CLOSE reports it */
	fresh();
	r_open("err.cfg", FA_WRITE | FA_CREATE_ALWAYS);
	r_write(host, 14);
	fail_after = writes;
	CHECK(r_close() != 0, "SD write error at CLOSE: CLOSE reports an error (ff_res %d)", MZFrepo.ff_res);
	remount();
	CHECK(readable("err.cfg", NULL, 0, &sz), "SD write error at CLOSE: after power-on %s",
	      sz == (FSIZE_t)-1 ? "no file (its entry never reached the card)" : "the file readable");

	/* 9. read, then saved again with the same text (term.cfg, fm.cfg: read at the start, saved at the end): the
	 *    cache page still holds the old text, the file was cut to 0 by CREATE_ALWAYS */
	fresh();
	r_open("term.cfg", FA_WRITE | FA_CREATE_ALWAYS);
	r_write(host, 14);
	r_close();
	r_open("term.cfg", FA_READ);
	r_read(back, 64);
	r_close();
	r_open("term.cfg", FA_WRITE | FA_CREATE_ALWAYS);
	r_write(host, 14);
	CHECK(r_close() == 0, "read, then the same text saved: CLOSE OK");
	remount();
	CHECK(readable("term.cfg", host, 14, &sz), "read, then the same text saved: 14 B, the same (size %lu)",
	      (unsigned long)sz);

	/* 10. the same over three pages: read whole, saved again the same */
	r_open("big.bin", FA_WRITE | FA_CREATE_ALWAYS);
	r_write(big, sizeof big);
	r_close();
	r_open("big.bin", FA_READ);
	r_read(back, sizeof big);
	r_close();
	r_open("big.bin", FA_WRITE | FA_CREATE_ALWAYS);
	r_write(big, sizeof big);
	CHECK(r_close() == 0, "10000 B read, then saved again the same: CLOSE OK");
	remount();
	CHECK(readable("big.bin", big, sizeof big, &sz), "10000 B read, then saved again the same: whole (size %lu)",
	      (unsigned long)sz);

	/* 11. the cache page full of another file's bytes: a new file written after a gap (SEEK past its end) has
	 *     zeros in the gap, not the old bytes */
	fresh();
	memset(REPODISK, 0xA5, sizeof REPODISK);
	r_open("gap.bin", FA_READ | FA_WRITE | FA_CREATE_ALWAYS);
	MZFrepo.ff_res = emu_REPODISC_seek(100);
	r_write("abcde", 5);
	CHECK(r_close() == 0, "a gap in a new file: CLOSE OK");
	remount();
	memset(back, 0, 105);
	memcpy(back + 100, "abcde", 5);
	CHECK(readable("gap.bin", back, 105, &sz), "a gap in a new file: 105 B, zeros in the gap (size %lu)",
	      (unsigned long)sz);

	printf("%d checks, %d failed\n", checks, failed);
	return failed ? 1 : 0;
}
