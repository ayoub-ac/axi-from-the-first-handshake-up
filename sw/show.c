// show.c - Exercise 14.6: a ring as a line of letters
#include "ring.h"

enum { RING = 8, SIZE = 64 };
static uint32_t out[RING][SIZE / 4] __attribute__((aligned(32)));
static uint32_t in[RING][SIZE / 4] __attribute__((aligned(32)));

// [show
static void ring_show(const char *when, const struct ring *r) {
    for (uint32_t i = 0; i < r->count; i++) {
        uint32_t place = (i + r->count - r->tail) % r->count;
        print("%c", place >= r->inside ? '.'         // free
                    : r->d[i].state & OWN ? 'D'      // of the DMA
                    : 'r');                          // ready for us
    }
    print("  %s\n", when);
}
// ]show

int main(void) {
    uint32_t state;
    uart_init(115200);
    mmu_init();
    mmu_rule(0x1F0, COMMON);
    caches_on();
    rings_init((struct descriptor *)0x1F000000, RING);
    ring_show("empty", &rx);
    for (uint32_t i = 0; i < 5; i++) ring_put(&rx, in[i], SIZE);
    ring_show("five buffers are given to the DMA", &rx);
    for (uint32_t i = 0; i < 2; i++) ring_put(&tx, out[i], SIZE);
    delay_us(10);
    ring_show("two packets have arrived", &rx);
    ring_get(&rx, &state);
    ring_show("the program has taken the first one", &rx);
    ring_put(&rx, in[0], SIZE);
    ring_show("and has given its buffer back", &rx);
    finish();
}
