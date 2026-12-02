/* Host stub of the lwIP 1.4.1 raw TCP and DNS API for the network code of the mk3b firmware (emu_NET.c,
   emu_CLOUD.c, emu_TCP.c), driven line by line by tests/fw/run_fwnet.py, run_fwcloud.py and run_fwtcp.py.
   A receive callback returning ERR_MEM refuses the data: lwIP keeps the pbuf (event "refused").

   Commands handled here (lwip_cmd): eth <0|1>, sndbuf <n>, time <ms>, dns <a.b.c.d>|fail, connected,
   rx <hex>[,<hex>...], fin, err, flags (prints "flags <n>" of the pcb). Events printed: tcp_new, connect <ip> <port>, tx <hex>, close, abort,
   dnsq <name> [literal], recved <n>, cbret <n>. A breach of the lwIP rules prints "BUG <what>".
   Several pcbs (the FTP client, run_fwftpc.py): the commands act on the current pcb (the newest, or pcb <id>);
   ids 1 adds the pcb's number to its events (tcp_new@2, connect@2 ..., tx@2 ..., close@2, abort@2, recved@2);
   acked <n> gives n bytes of the send buffer back and calls the sent callback. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "main.h"
#include "lwip/tcp.h"
#include "lwip/netif.h"
#include "lwip/dns.h"
#include "lwip_host.h"

char PHY_ETH_OK = 1;
volatile uint32_t LocalTime = 1000;
struct netif gnetif = { NETIF_FLAG_UP };

static struct tcp_pcb *cur;
static struct tcp_pcb *pcbs[64];
static int pcb_count, show_ids;
static u16_t next_sndbuf = 5840;
static dns_found_callback cb_dns;
static void *cb_dns_arg;
static char dns_name[80];
static int in_cb, aborted_in_cb, pbuf_frees;

static void bug(const char *what) { printf("BUG %s\n", what); }

/* an event of the pcb: "tag" or with ids "tag@<id>" */
static void ev(const char *tag, struct tcp_pcb *pcb)
{
	if (show_ids && pcb) printf("%s@%d", tag, pcb->id);
	else printf("%s", tag);
}

static void check(struct tcp_pcb *pcb, const char *fn)
{
	if (!pcb) { printf("BUG %s(NULL)\n", fn); return; }
	if (pcb->dead) printf("BUG %s on a closed pcb\n", fn);
}

struct tcp_pcb *tcp_new(void)
{
	struct tcp_pcb *p = calloc(1, sizeof(*p));
	p->snd_buf = next_sndbuf;
	p->id = ++pcb_count;
	if (p->id < 64) pcbs[p->id] = p;
	cur = p;
	ev("tcp_new", p);
	printf("\n");
	return p;
}

void tcp_setprio(struct tcp_pcb *pcb, u8_t prio) { (void)prio; check(pcb, "tcp_setprio"); }
void tcp_arg(struct tcp_pcb *pcb, void *arg) { (void)arg; check(pcb, "tcp_arg"); }
void tcp_recv(struct tcp_pcb *pcb, tcp_recv_fn recv) { check(pcb, "tcp_recv"); if (pcb) pcb->recv = recv; }
void tcp_err(struct tcp_pcb *pcb, tcp_err_fn err) { check(pcb, "tcp_err"); if (pcb) pcb->err = err; }

err_t tcp_connect(struct tcp_pcb *pcb, ip_addr_t *ipaddr, u16_t port, tcp_connected_fn connected)
{
	u32_t a = ipaddr->addr;
	check(pcb, "tcp_connect");
	ev("connect", pcb);
	printf(" %u.%u.%u.%u %u\n", a & 255, (a >> 8) & 255, (a >> 16) & 255, a >> 24, port);
	if (pcb) pcb->connected = connected;
	return ERR_OK;
}

err_t tcp_write(struct tcp_pcb *pcb, const void *dataptr, u16_t len, u8_t apiflags)
{
	const uint8_t *d = dataptr;
	u16_t i;
	check(pcb, "tcp_write");
	if (!(apiflags & TCP_WRITE_FLAG_COPY)) bug("tcp_write without COPY");
	if (len > pcb->snd_buf) return ERR_MEM;
	pcb->snd_buf -= len;
	ev("tx", pcb);
	printf(" ");
	for (i = 0; i < len; i++) printf("%02x", d[i]);
	printf("\n");
	return ERR_OK;
}

err_t tcp_output(struct tcp_pcb *pcb) { check(pcb, "tcp_output"); return ERR_OK; }
void tcp_recved(struct tcp_pcb *pcb, u16_t len) { check(pcb, "tcp_recved"); ev("recved", pcb); printf(" %u\n", len); }

err_t tcp_close(struct tcp_pcb *pcb)
{
	check(pcb, "tcp_close");
	pcb->dead = 1;
	ev("close", pcb);
	printf("\n");
	return ERR_OK;
}

void tcp_abort(struct tcp_pcb *pcb)
{
	check(pcb, "tcp_abort");
	pcb->dead = 1;
	if (in_cb) aborted_in_cb = 1;
	ev("abort", pcb);
	printf("\n");
	/* lwIP calls the err callback of an aborted pcb (the firmware clears it first) */
	if (pcb->err) { tcp_err_fn e = pcb->err; pcb->err = NULL; e(NULL, ERR_ABRT); }
}

u8_t pbuf_free(struct pbuf *p) { (void)p; pbuf_frees++; return 1; }
void tcp_sent(struct tcp_pcb *pcb, tcp_sent_fn sent) { check(pcb, "tcp_sent"); if (pcb) pcb->sent = sent; }
void tcp_poll(struct tcp_pcb *pcb, tcp_poll_fn poll, u8_t interval) { (void)poll; (void)interval; check(pcb, "tcp_poll"); }

u16_t pbuf_copy_partial(struct pbuf *p, void *dataptr, u16_t len, u16_t offset)
{
	u16_t n = 0;
	for (; p && n < len; p = p->next) {
		u16_t i;
		for (i = 0; i < p->len && n < len; i++) {
			if (offset) { offset--; continue; }
			((uint8_t *)dataptr)[n++] = ((uint8_t *)p->payload)[i];
		}
	}
	return n;
}

err_t dns_gethostbyname(const char *hostname, ip_addr_t *addr, dns_found_callback found, void *callback_arg)
{
	unsigned a, b, c, d;
	char tail;
	if (!strcmp(hostname, "bad")) { printf("dnsq bad\n"); return ERR_ARG; }
	if (sscanf(hostname, "%u.%u.%u.%u%c", &a, &b, &c, &d, &tail) == 4) {
		addr->addr = a | (b << 8) | (c << 16) | (d << 24);
		printf("dnsq %s literal\n", hostname);
		return ERR_OK;
	}
	strncpy(dns_name, hostname, sizeof(dns_name) - 1);
	cb_dns = found;
	cb_dns_arg = callback_arg;
	printf("dnsq %s\n", hostname);
	return ERR_INPROGRESS;
}

int unhex(const char *s, uint8_t *out, int max)
{
	int n = 0;
	unsigned v;
	while (s[0] && s[1] && n < max && sscanf(s, "%2x", &v) == 1) { out[n++] = (uint8_t)v; s += 2; }
	return n;
}

static void cb_done(err_t r)
{
	printf("cbret %d\n", r);
	if (aborted_in_cb && r != ERR_ABRT) bug("callback aborted the pcb but did not return ERR_ABRT");
	if (!aborted_in_cb && r == ERR_ABRT) bug("callback returned ERR_ABRT without tcp_abort");
	in_cb = 0;
	aborted_in_cb = 0;
}

static uint8_t rxbuf[8][4096];

int lwip_cmd(const char *cmd, char *arg)
{
	if (!strcmp(cmd, "eth")) PHY_ETH_OK = (char)atoi(arg);
	else if (!strcmp(cmd, "sndbuf")) { next_sndbuf = (u16_t)atoi(arg); if (cur) cur->snd_buf = next_sndbuf; }
	else if (!strcmp(cmd, "time")) LocalTime += (uint32_t)atol(arg);
	else if (!strcmp(cmd, "dns")) {
		ip_addr_t a;
		dns_found_callback f = cb_dns;
		cb_dns = NULL;
		if (!f) bug("dns answer without a query");
		else if (!strcmp(arg, "fail")) f(dns_name, NULL, cb_dns_arg);
		else {
			unsigned x = 0, y = 0, z = 0, w = 0;
			sscanf(arg, "%u.%u.%u.%u", &x, &y, &z, &w);
			a.addr = x | (y << 8) | (z << 16) | (w << 24);
			f(dns_name, &a, cb_dns_arg);
		}
	}
	else if (!strcmp(cmd, "ids")) show_ids = atoi(arg);
	else if (!strcmp(cmd, "pcb")) {
		int i = atoi(arg);
		if ((i <= 0) || (i >= 64) || !pcbs[i]) bug("pcb: no such pcb");
		else cur = pcbs[i];
	}
	else if (!strcmp(cmd, "acked")) {
		u16_t n = (u16_t)atoi(arg);
		if (!cur || cur->dead) bug("acked without an open pcb");
		else {
			cur->snd_buf += n;
			if (cur->sent) { in_cb = 1; cb_done(cur->sent(NULL, cur, n)); }
		}
	}
	else if (!strcmp(cmd, "connected")) {
		if (!cur || !cur->connected || cur->dead) bug("connected without a connecting pcb");
		else {
			tcp_connected_fn f = cur->connected;
			cur->connected = NULL;
			in_cb = 1;
			cb_done(f(NULL, cur, ERR_OK));
		}
	}
	else if (!strcmp(cmd, "rx")) {
		struct pbuf chain[8];
		int n = 0, i, tot = 0;
		char *s = arg;
		while (s && *s && n < 8) {
			char *comma = strchr(s, ',');
			if (comma) *comma = 0;
			chain[n].len = (u16_t)unhex(s, rxbuf[n], sizeof(rxbuf[n]));
			chain[n].payload = rxbuf[n];
			tot += chain[n].len;
			n++;
			s = comma ? comma + 1 : NULL;
		}
		for (i = 0; i < n; i++) {
			chain[i].next = (i + 1 < n) ? &chain[i + 1] : NULL;
			chain[i].tot_len = (u16_t)tot;
			tot -= chain[i].len;
		}
		if (!cur || !cur->recv || cur->dead) bug("rx without an open pcb");
		else {
			err_t r;
			pbuf_frees = 0;
			in_cb = 1;
			r = cur->recv(NULL, cur, &chain[0], ERR_OK);
			cb_done(r);
			if (r == ERR_MEM) {
				printf("refused\n");
				if (pbuf_frees) printf("BUG a refused pbuf freed %d times\n", pbuf_frees);
			} else if (pbuf_frees != 1) printf("BUG pbuf freed %d times\n", pbuf_frees);
		}
	}
	else if (!strcmp(cmd, "flags")) printf("flags %u\n", cur ? cur->flags : 0);
	else if (!strcmp(cmd, "fin")) {
		if (!cur || !cur->recv || cur->dead) bug("fin without an open pcb");
		else { in_cb = 1; cb_done(cur->recv(NULL, cur, NULL, ERR_OK)); }
	}
	else if (!strcmp(cmd, "err")) {
		if (!cur || cur->dead) bug("err without a pcb");
		else {
			tcp_err_fn e = cur->err;
			cur->dead = 1;
			if (e) e(NULL, ERR_RST);
		}
	}
	else return 0;
	return 1;
}
