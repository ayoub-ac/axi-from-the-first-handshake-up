// ring.c - the driver for the DMA with its two rings
#include "ring.h"

struct ring tx, rx;

// [init
void rings_init(struct descriptor *place, uint32_t count) {
    DMA_CONTROL = 0;
    for (uint32_t i = 0; i < 2 * count; i++) place[i].state = 0;
    dsb();                                   // empty before the DMA looks
    tx = (struct ring){place, count, 0, 0, 0, &DMA_TX_KICK};
    rx = (struct ring){place + count, count, 0, 0, 0, &DMA_RX_KICK};
    DMA_TX_RING = (uint32_t)tx.d;
    DMA_RX_RING = (uint32_t)rx.d;
    DMA_TX_COUNT = DMA_RX_COUNT = count;
    DMA_EVENTS = EVENTS_TX | EVENTS_RX | EVENTS_ERROR;
    DMA_CONTROL = CONTROL_TX_ON | CONTROL_RX_ON;
}
// ]init

// [put
int ring_put(struct ring *r, void *buffer, uint32_t size) {
    if (r->inside == r->count) return 0;     // the ring is full
    struct descriptor *d = &r->d[r->head];
    d->address = (uint32_t)buffer;
    d->size = size;
    dmb();                                   // first the job,
    d->state = OWN;                          // then the owner,
    dsb();
    *r->kick = 1;                            // then the bell
    r->head = r->head + 1 == r->count ? 0 : r->head + 1;
    r->inside++;
    return 1;
}
// ]put

// [get
void *ring_get(struct ring *r, uint32_t *state) {
    struct descriptor *d = &r->d[r->tail];
    if (!r->inside || d->state & OWN) return 0;
    dmb();                                   // now the rest is true
    *state = d->state;
    r->tail = r->tail + 1 == r->count ? 0 : r->tail + 1;
    r->inside--;
    return (void *)d->address;
}
// ]get
