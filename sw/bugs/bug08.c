// bug08.c - two packets at a time go around the loop, and both are
// counted by the interrupt handler
#include "../ring.h"

enum { ROUNDS = 250 };
static uint32_t out[2][256] __attribute__((aligned(32)));
static uint32_t in[4][256] __attribute__((aligned(32)));
static volatile uint32_t arrived;

// [handler
static void dma_irq(void) {
    uint32_t state;
    void *p;
    DMA_EVENTS = DMA_EVENTS;                 // seen           //! good
    while ((p = ring_get(&rx, &state))) {
        cache_invalidate(p, sizeof in[0]);
        arrived++;
        ring_put(&rx, p, sizeof in[0]);
    }
    DMA_EVENTS = DMA_EVENTS;                 // seen           //! bad
}
// ]handler

// [round
static int round_trip(uint32_t words) {      // 0: nobody came back
    uint32_t state, want = arrived + 2;
    for (int k = 0; k < 2; k++) ring_put(&tx, out[k], 4 * words);
    uint64_t end = time_now() + HZ_TIMER / 1000;           // 1 ms
    while (arrived != want)
        if (time_now() > end) return 0;
    while (ring_get(&tx, &state));
    return 1;
}
// ]round

int main(void) {
    uart_init(115200);
    mmu_init();
    mmu_rule(0x1F0, COMMON);
    caches_on();
    gic_init();
    irq_connect(IRQ_PL0, dma_irq, 8, LEVEL);
    rings_init((struct descriptor *)0x1F000000, 4);
    for (int k = 0; k < 4; k++) ring_put(&rx, in[k], sizeof in[k]);
    DMA_IRQ_COUNT = 1;
    DMA_IRQ_TIME = 100;
    DMA_IRQ_ENABLE = EVENTS_RX;
    irqs_on();
    cache_clean(out, sizeof out);
    for (uint32_t n = 1; n <= ROUNDS; n++)
        if (!round_trip(n)) {
            print("round %u stands still\n", n);
            print("the DMA has stored %u packets, ", DMA_RX_PACKETS);
            print("the program has seen %u\n", arrived);
            finish();
        }
    print("%u rounds, %u packets\n", ROUNDS, arrived);
    finish();
}
