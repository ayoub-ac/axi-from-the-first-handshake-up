// forward.c - Exercise 15.6: received packets are sent on without a copy
#include "ring.h"

enum { RING = 8, SIZE = 256, WORDS = SIZE / 4, FLYING = 4, END = 100 };
static uint32_t buffer[2 * FLYING][WORDS] __attribute__((aligned(32)));
static uint32_t forwarded, wrong;

static void check(const uint32_t *p) {
    for (uint32_t i = 2; i < WORDS; i++) wrong += p[i] != p[1] * i;
}

// [forward
static void forward(void) {
    uint32_t state, *p;
    while ((p = ring_get(&rx, &state))) {
        cache_invalidate(p, SIZE);
        check(p);
        p[0]++;                              // one more way
        cache_clean(p, 32);                  // only this line is new
        ring_put(&tx, p, SIZE);
        forwarded++;
    }
    while ((p = ring_get(&tx, &state))) {    // it has left: a free buffer
        cache_invalidate(p, SIZE);
        ring_put(&rx, p, SIZE);
    }
}
// ]forward

int main(void) {
    uart_init(115200);
    mmu_init();
    mmu_rule(0x1F0, COMMON);
    caches_on();
    rings_init((struct descriptor *)0x1F000000, RING);
    for (uint32_t k = 0; k < FLYING; k++) {
        cache_invalidate(buffer[k], SIZE);
        ring_put(&rx, buffer[k], SIZE);
    }
    for (uint32_t k = FLYING; k < 2 * FLYING; k++) {
        uint32_t *p = buffer[k];
        p[0] = 0;
        p[1] = k;
        for (uint32_t i = 2; i < WORDS; i++) p[i] = k * i;
        cache_clean(p, SIZE);
        ring_put(&tx, p, SIZE);
    }
    while (forwarded < END) forward();
    print("%u packets forwarded, %u words wrong\n", forwarded, wrong);
    finish();
}
