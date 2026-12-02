/* Host stub of lwIP netif for emu_NET.c. */
#ifndef STUB_LWIP_NETIF_H
#define STUB_LWIP_NETIF_H

#include "lwip/tcp.h"

#define NETIF_FLAG_UP 0x01U

struct netif { u8_t flags; };

#define netif_is_up(netif) (((netif)->flags & NETIF_FLAG_UP) ? (u8_t)1 : (u8_t)0)

#endif
