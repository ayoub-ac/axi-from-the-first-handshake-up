// ring.h - the driver for the DMA with its two rings
#pragma once
#include "dma.h"
#include "zynq_lib.h"

// [types
struct descriptor {                          // 16 bytes, as ring.vhd
    uint32_t address, size;
    volatile uint32_t state;                 // OWN: it belongs to the DMA
    uint32_t mine;                           // the DMA never touches it
};
enum { OWN = 1u << 31, FAILED = 1 << 30, CUT = 1 << 29,
       BYTES = 0xFFFFFF };

struct ring {
    struct descriptor *d;
    uint32_t count, head, tail, inside;      // head: put, tail: get
    volatile uint32_t *kick;
};
// ]types

extern struct ring tx, rx;

void rings_init(struct descriptor *place, uint32_t count);
int ring_put(struct ring *r, void *buffer, uint32_t size);
void *ring_get(struct ring *r, uint32_t *state);     // 0: nothing ready
