// amd.c - the same work with the AXI DMA of AMD (PG021), registers only
#include "zynq_lib.h"

// [registers
#define AMD_BASE        0x43C00000
#define CR(way)         REG(AMD_BASE + (way) + 0x00)   // DMACR
#define SR(way)         REG(AMD_BASE + (way) + 0x04)   // DMASR
#define CURDESC(way)    REG(AMD_BASE + (way) + 0x08)
#define TAILDESC(way)   REG(AMD_BASE + (way) + 0x10)
enum { MM2S = 0x00, S2MM = 0x30 };
enum { RUN = 1 << 0, RESET = 1 << 2, IOC = 1 << 12, DELAY = 1 << 13,
       ERROR = 1 << 14, THRESHOLD = 16, TIMEOUT = 24 };
// ]registers

// [descriptor
struct bd {                                  // 64 bytes for each one
    uint32_t next, next_high, address, address_high, empty[2];
    uint32_t control;                        // size, first and last part
    volatile uint32_t status;                // 0 before it goes in
    uint32_t mine[8];
} __attribute__((aligned(64)));
enum { SOF = 1 << 27, EOF = 1 << 26, DONE = 1u << 31, BAD = 7 << 28,
       BYTES = 0x3FFFFFF };
// ]descriptor

enum { RING = 16, SIZE = 1024, PACKETS = 200 };
struct ring { struct bd *d; uint32_t way, head, tail, inside; };
static struct ring tx = {(struct bd *)0x1F000000, MM2S, 0, 0, 0};
static struct ring rx = {(struct bd *)0x1F001000, S2MM, 0, 0, 0};
static uint32_t out[RING][SIZE / 4] __attribute__((aligned(32)));
static uint32_t in[RING][SIZE / 4] __attribute__((aligned(32)));
static volatile uint32_t interrupts, arrived, wrong;
static uint32_t sent;

// [start
static void start(struct ring *r, uint32_t count) {
    for (uint32_t i = 0; i < RING; i++) {    // a chain that closes itself
        r->d[i].next = (uint32_t)&r->d[(i + 1) % RING];
        r->d[i].next_high = r->d[i].address_high = 0;
        r->d[i].status = 0;
    }
    dsb();
    CURDESC(r->way) = (uint32_t)r->d;        // only while it stands still
    CR(r->way) = RUN | IOC | DELAY | ERROR | count << THRESHOLD
                 | 80u << TIMEOUT;           // 80 x 125 clocks
}
// ]start

// [put
static void put(struct ring *r, void *buffer, uint32_t size) {
    struct bd *d = &r->d[r->head];
    d->address = (uint32_t)buffer;
    d->control = size | (r->way == MM2S ? SOF | EOF : 0);
    d->status = 0;
    dsb();
    TAILDESC(r->way) = (uint32_t)d;          // go on up to this one
    r->head = (r->head + 1) % RING;
    r->inside++;
}

static void *get(struct ring *r, uint32_t *status) {
    struct bd *d = &r->d[r->tail];
    if (!r->inside || !(d->status & DONE)) return 0;
    dmb();
    *status = d->status;
    r->tail = (r->tail + 1) % RING;
    r->inside--;
    return (void *)d->address;
}
// ]put

static void send(void) {
    uint32_t status;
    while (get(&tx, &status)) wrong += (status & BAD) != 0;
    while (sent < PACKETS && tx.inside < RING) {
        uint32_t *p = out[tx.head];
        p[0] = sent;
        p[SIZE / 4 - 1] = ~sent;
        cache_clean(p, SIZE);
        put(&tx, p, SIZE);
        sent++;
    }
}

static void rx_irq(void) {
    uint32_t status, *p;
    SR(S2MM) = SR(S2MM) & (IOC | DELAY | ERROR);
    interrupts++;
    while ((p = get(&rx, &status))) {
        cache_invalidate(p, SIZE);
        wrong += (status & BYTES & 0xFFFF) != SIZE || (status & BAD)
                 || p[0] != arrived || p[SIZE / 4 - 1] != ~arrived;
        arrived++;
        put(&rx, p, SIZE);
    }
    send();
}

static void run(uint32_t count) {
    CR(MM2S) = RESET;                        // stops both directions
    while (CR(MM2S) & RESET);
    interrupts = arrived = wrong = sent = 0;
    tx.head = tx.tail = tx.inside = rx.head = rx.tail = rx.inside = 0;
    start(&tx, 1);
    start(&rx, count);
    for (uint32_t i = 0; i < RING; i++) {
        cache_invalidate(in[i], SIZE);
        put(&rx, in[i], SIZE);
    }
    irqs_off();
    send();
    while (arrived < PACKETS) {
        wfi();
        irqs_on();
        isb();
        irqs_off();
    }
    print("every %u packets: %u arrived, %u wrong, %u interrupts\n",
          count, arrived, wrong, interrupts);
}

int main(void) {
    uart_init(115200);
    mmu_init();
    mmu_rule(0x1F0, COMMON);
    caches_on();
    gic_init();
    irq_connect(IRQ_PL0 + 1, rx_irq, 8, LEVEL);
    run(1);
    run(8);
    print("status: %x %x\n", SR(MM2S), SR(S2MM));
    finish();
}
