/* Host stub of lwIP for the firmware network tests (lwip_host.c). */
#ifndef LWIP_HOST_H
#define LWIP_HOST_H

#include <stdint.h>

int lwip_cmd(const char *cmd, char *arg);	/* 1 = the command was a lwIP one */
int unhex(const char *s, uint8_t *out, int max);

#endif
