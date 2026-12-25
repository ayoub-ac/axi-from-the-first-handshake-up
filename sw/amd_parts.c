// amd_parts.c - one packet from two places, into buffers that are too
// small for it, with the AXI DMA of AMD
#include "zynq_lib.h"

#define BASE            0x43C00000
#define CR(way)         REG(BASE + (way) + 0x00)
#define SR(way)         REG(BASE + (way) + 0x04)
#define CURDESC(way)    REG(BASE + (way) + 0x08)
#define TAILDESC(way)   REG(BASE + (way) + 0x10)
enum { MM2S = 0x00, S2MM = 0x30, RUN = 1 << 0 };
enum { SOF = 1 << 27, EOF = 1 << 26, DONE = 1u << 31 };

struct bd {
    uint32_t next, next_high, address, address_high, empty[2];
    uint32_t control;
    volatile uint32_t status;
    uint32_t mine[8];
} __attribute__((aligned(64)));

static struct bd *const tx = (struct bd *)0x1F000000;
static struct bd *const rx = (struct bd *)0x1F001000;
static uint32_t header[8] __attribute__((aligned(32)));
static uint32_t samples[256] __attribute__((aligned(32)));
static uint32_t in[4][128] __attribute__((aligned(32)));

static void chain(struct bd *d, uint32_t way) {
    for (uint32_t i = 0; i < 4; i++) {
        d[i].next = (uint32_t)&d[(i + 1) % 4];
        d[i].next_high = d[i].address_high = d[i].status = 0;
    }
    dsb();
    CURDESC(way) = (uint32_t)d;
    CR(way) = RUN;
}

int main(void) {
    uart_init(115200);
    mmu_init();
    mmu_rule(0x1F0, COMMON);
    caches_on();
    for (uint32_t i = 0; i < 4; i++) header[i] = 0xA0 + i;
    for (uint32_t i = 0; i < 256; i++) samples[i] = i;
    cache_clean(header, sizeof header);
    cache_clean(samples, sizeof samples);
    cache_invalidate(in, sizeof in);
    chain(rx, S2MM);
    chain(tx, MM2S);
    // [parts
    for (uint32_t i = 0; i < 4; i++) {       // four small buffers
        rx[i].address = (uint32_t)in[i];
        rx[i].control = sizeof in[i];
    }
    tx[0].address = (uint32_t)header;        // the packet begins here
    tx[0].control = 16 | SOF;
    tx[1].address = (uint32_t)samples;       // and ends there
    tx[1].control = sizeof samples | EOF;
    dsb();
    TAILDESC(S2MM) = (uint32_t)&rx[3];
    TAILDESC(MM2S) = (uint32_t)&tx[1];
    // ]parts
    while (!(rx[2].status & DONE)) delay_us(1);
    cache_invalidate(in, sizeof in);
    for (uint32_t i = 0; i < 4; i++)
        print("buffer %u: status %08x, first word %x\n", i, rx[i].status,
              in[i][0]);
    finish();
}
