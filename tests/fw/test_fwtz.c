/* Host test of the POSIX TZ conversion of the mk3b firmware (NTP clock, src/emu_DNS.c), see run_fwtz.py.
 * Reads lines "TZ<TAB>seconds since 1970 UTC" and prints "ERR" or "YYYY-MM-DD hh:mm:ss offset". */
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "tz_block.c"

int main(void)
{
	char line[256];

	while (fgets(line, sizeof(line), stdin)) {
		char *tab = strchr(line, '\t');
		tz_t tz;
		long long t, l;
		int32_t off, y, days, sod;
		uint32_t m, d;

		if (!tab) continue;
		*tab = 0;
		t = atoll(tab + 1);
		if (tz_parse(line, &tz)) {
			printf("ERR\n");
			continue;
		}
		off = tz_offset(&tz, t);
		l = t + off;
		days = (int32_t)(l / 86400);
		sod = (int32_t)(l % 86400);
		tz_civil(days, &y, &m, &d);
		printf("%04d-%02u-%02u %02d:%02d:%02d %d\n", (int)y, (unsigned)m, (unsigned)d,
		       (int)(sod / 3600), (int)((sod / 60) % 60), (int)(sod % 60), (int)off);
	}
	return 0;
}
