// loop.c - packets through both rings, and how often the DMA interrupts
#include "ring.h"

enum { RING = 16, SIZE = 1024, PACKETS = 200 };
static uint32_t out[RING][SIZE / 4] __attribute__((aligned(32)));
static uint32_t in[RING][SIZE / 4] __attribute__((aligned(32)));
static volatile uint32_t interrupts, arrived, wrong;
static uint32_t sent;

// [send
static void send(void) {                     // as many as there is room
    uint32_t state;
    while (ring_get(&tx, &state)) wrong += state >> 29;
    while (sent < PACKETS && tx.inside < RING) {
        uint32_t *p = out[tx.head];
        p[0] = sent;
        p[SIZE / 4 - 1] = ~sent;
        cache_clean(p, SIZE);
        ring_put(&tx, p, SIZE);
        sent++;
    }
}
// ]send

// [handler
static void dma_irq(void) {
    uint32_t state, *p;
    DMA_EVENTS = DMA_EVENTS;                 // first clear, then look
    interrupts++;
    while ((p = ring_get(&rx, &state))) {
        cache_invalidate(p, SIZE);
        wrong += (state & BYTES) != SIZE || p[0] != arrived
                 || p[SIZE / 4 - 1] != ~arrived;
        arrived++;
        ring_put(&rx, p, SIZE);              // the buffer is free again
    }
    send();
}
// ]handler

static void run(uint32_t count, uint32_t clocks) {
    interrupts = arrived = wrong = sent = 0;
    DMA_IRQ_COUNT = count;
    DMA_IRQ_TIME = clocks;
    uint64_t t = time_now(), idle = 0;
    DMA_MON_RUN = 1;                         // clears and starts it
    irqs_off();
    send();
    while (arrived < PACKETS) {
        uint64_t a = time_now();
        wfi();                               // wakes up although masked
        idle += time_now() - a;
        irqs_on();
        isb();
        irqs_off();
    }
    DMA_MON_RUN = 0;
    t = time_now() - t;
    uint32_t us = t / (HZ_TIMER / 1000000);
    print("every %u packets: %u interrupts, %u wrong, %u us, "
          "%u %% of them asleep\n",
          count, interrupts, wrong, us, (uint32_t)(idle * 100 / t));
}

// [where
static void where(void) {                    // the clocks of the last run
    uint32_t all = DMA_MON_CLOCKS / 100;
    print("words %u %%, no data %u %%, no room %u %%, nothing %u %%\n",
          DMA_MON_BEATS / all, DMA_MON_NO_DATA / all,
          DMA_MON_NO_ROOM / all, DMA_MON_NOTHING / all);
    print("latency %u clocks\n", DMA_MON_LATENCY / DMA_MON_BURSTS);
}
// ]where

int main(void) {
    uart_init(115200);
    mmu_init();
    mmu_rule(0x1F0, COMMON);                 // the descriptors
    caches_on();
    gic_init();
    irq_connect(IRQ_PL0, dma_irq, 8, LEVEL);
    rings_init((struct descriptor *)0x1F000000, RING);
    for (uint32_t i = 0; i < RING; i++) {
        cache_invalidate(in[i], SIZE);
        ring_put(&rx, in[i], SIZE);
    }
    DMA_IRQ_ENABLE = EVENTS_RX | EVENTS_ERROR;
    run(1, 10000);
    run(4, 10000);
    run(8, 10000);
    where();
    finish();
}
