/* Host stub of lwIP 1.4.1 DNS for emu_NET.c. */
#ifndef STUB_LWIP_DNS_H
#define STUB_LWIP_DNS_H

#include "lwip/tcp.h"

typedef void (*dns_found_callback)(const char *name, ip_addr_t *ipaddr, void *callback_arg);

err_t dns_gethostbyname(const char *hostname, ip_addr_t *addr, dns_found_callback found, void *callback_arg);

#endif
