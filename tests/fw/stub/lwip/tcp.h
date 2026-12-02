/* Host stub of the lwIP 1.4.1 raw TCP API used by emu_NET.c, emu_CLOUD.c, emu_FTPC.c and emu_TCP.c
   (tests/fw/lwip_host.c implements it). */
#ifndef STUB_LWIP_TCP_H
#define STUB_LWIP_TCP_H

#include <stdint.h>

#define LWIP_TCP 1
#define LWIP_UNUSED_ARG(x) (void)(x)

typedef uint8_t u8_t;
typedef uint16_t u16_t;
typedef uint32_t u32_t;
typedef int8_t err_t;

#define ERR_OK          0
#define ERR_MEM        -1
#define ERR_BUF        -2
#define ERR_TIMEOUT    -3
#define ERR_RTE        -4
#define ERR_INPROGRESS -5
#define ERR_VAL        -6
#define ERR_WOULDBLOCK -7
#define ERR_USE        -8
#define ERR_ISCONN     -9
#define ERR_ABRT      -10
#define ERR_RST       -11
#define ERR_CLSD      -12
#define ERR_CONN      -13
#define ERR_ARG       -14
#define ERR_IF        -15

struct ip_addr { u32_t addr; };
typedef struct ip_addr ip_addr_t;

struct tcp_pcb;

struct pbuf {
	struct pbuf *next;
	void *payload;
	u16_t tot_len;
	u16_t len;
};

typedef err_t (*tcp_recv_fn)(void *arg, struct tcp_pcb *tpcb, struct pbuf *p, err_t err);
typedef err_t (*tcp_connected_fn)(void *arg, struct tcp_pcb *tpcb, err_t err);
typedef void (*tcp_err_fn)(void *arg, err_t err);
typedef err_t (*tcp_sent_fn)(void *arg, struct tcp_pcb *tpcb, u16_t len);
typedef err_t (*tcp_poll_fn)(void *arg, struct tcp_pcb *tpcb);

struct tcp_pcb {
	u16_t snd_buf;
	u8_t flags;
	u8_t dead;
	int id;
	tcp_recv_fn recv;			/* the callbacks of this pcb (the stub's commands act on the current pcb) */
	tcp_err_fn err;
	tcp_connected_fn connected;
	tcp_sent_fn sent;
};

#define TCP_PRIO_NORMAL 64
#define TCP_MSS 1460
#define TCP_WND (2 * TCP_MSS)       /* as src/lwipopts.h of the firmware */
#define TCP_SND_BUF (4 * TCP_MSS)
#define TCP_WRITE_FLAG_COPY 0x01
#define TF_NODELAY 0x40

#define tcp_sndbuf(pcb) ((pcb)->snd_buf)
#define tcp_nagle_disable(pcb) ((pcb)->flags |= TF_NODELAY)

struct tcp_pcb *tcp_new(void);
void tcp_setprio(struct tcp_pcb *pcb, u8_t prio);
void tcp_arg(struct tcp_pcb *pcb, void *arg);
void tcp_recv(struct tcp_pcb *pcb, tcp_recv_fn recv);
void tcp_err(struct tcp_pcb *pcb, tcp_err_fn err);
err_t tcp_connect(struct tcp_pcb *pcb, ip_addr_t *ipaddr, u16_t port, tcp_connected_fn connected);
err_t tcp_write(struct tcp_pcb *pcb, const void *dataptr, u16_t len, u8_t apiflags);
err_t tcp_output(struct tcp_pcb *pcb);
void tcp_recved(struct tcp_pcb *pcb, u16_t len);
err_t tcp_close(struct tcp_pcb *pcb);
void tcp_abort(struct tcp_pcb *pcb);
u8_t pbuf_free(struct pbuf *p);
void tcp_sent(struct tcp_pcb *pcb, tcp_sent_fn sent);
void tcp_poll(struct tcp_pcb *pcb, tcp_poll_fn poll, u8_t interval);
u16_t pbuf_copy_partial(struct pbuf *p, void *dataptr, u16_t len, u16_t offset);

#endif
