// amd_long.c - Exercise 16.6: packets that need several buffers, with
// the AXI DMA of AMD
#include "zynq_lib.h"

#define BASE            0x43C00000
#define CR(way)         REG(BASE + (way) + 0x00)
#define CURDESC(way)    REG(BASE + (way) + 0x08)
#define TAILDESC(way)   REG(BASE + (way) + 0x10)
enum { MM2S = 0x00, S2MM = 0x30, RUN = 1 << 0 };
enum { SOF = 1 << 27, EOF = 1 << 26, DONE = 1u << 31, BAD = 7 << 28,
       BYTES = 0xFFFF };
enum { RING = 16, ROOM = 256, LONGEST = 1500, PACKETS = 60 };

struct bd {
    uint32_t next, next_high, address, address_high, empty[2];
    uint32_t control;
    volatile uint32_t status;
    uint32_t mine[8];
} __attribute__((aligned(64)));

static struct bd *const tx = (struct bd *)0x1F000000;
static struct bd *const rx = (struct bd *)0x1F001000;
static uint32_t tail;
static uint8_t out[LONGEST + 4] __attribute__((aligned(32)));
static uint8_t in[RING][ROOM] __attribute__((aligned(32)));
static uint8_t packet[LONGEST + ROOM];

static void chain(struct bd *d, uint32_t way) {
    for (uint32_t i = 0; i < RING; i++) {
        d[i].next = (uint32_t)&d[(i + 1) % RING];
        d[i].next_high = d[i].address_high = d[i].status = 0;
    }
    dsb();
    CURDESC(way) = (uint32_t)d;
    CR(way) = RUN;
}

static void give(uint32_t i) {               // an empty buffer
    cache_invalidate(in[i], ROOM);
    rx[i].address = (uint32_t)in[i];
    rx[i].control = ROOM;
    rx[i].status = 0;
    dsb();
    TAILDESC(S2MM) = (uint32_t)&rx[i];
}

// [receive
static uint32_t receive(void) {              // bytes, 0: not complete
    uint32_t i = tail, bytes = 0;
    while (!(rx[i].status & EOF)) {          // is the end there?
        if (!(rx[i].status & DONE)) return 0;
        i = (i + 1) % RING;
    }
    dmb();
    for (;;) {                               // collect the parts
        uint32_t status = rx[tail].status, *from = (uint32_t *)in[tail];
        cache_invalidate(from, ROOM);
        for (uint32_t k = 0; k < ROOM / 4; k++)
            ((uint32_t *)(packet + bytes))[k] = from[k];
        bytes += status & BYTES;
        give(tail);
        tail = (tail + 1) % RING;
        if (status & EOF) return bytes;
    }
}
// ]receive

int main(void) {
    uint32_t wrong = 0, parts = 0, random = 1;
    uart_init(115200);
    mmu_init();
    mmu_rule(0x1F0, COMMON);
    caches_on();
    chain(rx, S2MM);
    chain(tx, MM2S);
    for (uint32_t i = 0; i < RING; i++) give(i);
    for (uint32_t n = 0; n < PACKETS; n++) {
        random = random * 1103515245 + 12345;
        uint32_t size = 1 + (random >> 16) % LONGEST, got;
        for (uint32_t k = 0; k < size; k++) out[k] = n + k * 7;
        cache_clean(out, size);
        struct bd *d = &tx[n % RING];
        d->address = (uint32_t)out;
        d->control = size | SOF | EOF;
        d->status = 0;
        dsb();
        TAILDESC(MM2S) = (uint32_t)d;
        while (!(got = receive())) delay_us(1);
        wrong += got != size;
        for (uint32_t k = 0; k < size; k++)
            wrong += packet[k] != (uint8_t)(n + k * 7);
        parts += (size + ROOM - 1) / ROOM;
    }
    print("%u packets in %u buffers, %u bytes wrong\n", PACKETS, parts,
          wrong);
    finish();
}
