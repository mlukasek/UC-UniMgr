/* Host stub of FatFs (R0.13 codes) for emu_CLOUD.c and emu_FTPC.c: files in memory (tests/fw/test_fwcloud.c,
   test_fwftpc.c implement the functions). */
#ifndef STUB_FF_H
#define STUB_FF_H

typedef unsigned int UINT;

typedef enum {
	FR_OK = 0, FR_DISK_ERR, FR_INT_ERR, FR_NOT_READY, FR_NO_FILE, FR_NO_PATH, FR_INVALID_NAME, FR_DENIED,
	FR_EXIST, FR_INVALID_OBJECT, FR_WRITE_PROTECTED, FR_INVALID_DRIVE, FR_NOT_ENABLED, FR_NO_FILESYSTEM,
	FR_MKFS_ABORTED, FR_TIMEOUT, FR_LOCKED, FR_NOT_ENOUGH_CORE, FR_TOO_MANY_OPEN_FILES, FR_INVALID_PARAMETER
} FRESULT;

typedef struct {
	unsigned char *data;
	UINT len, cap;
	FRESULT fail;		/* f_write returns this when not FR_OK */
	UINT room;			/* f_write writes at most this many bytes in all (a full card) */
	UINT pos;			/* f_read */
} FIL;

#define FA_READ 0x01
#define f_size(fp) ((fp)->len)

FRESULT f_write(FIL *fp, const void *buff, UINT btw, UINT *bw);
FRESULT f_open(FIL *fp, const char *path, unsigned char mode);
FRESULT f_read(FIL *fp, void *buff, UINT btr, UINT *br);
FRESULT f_close(FIL *fp);

#endif
