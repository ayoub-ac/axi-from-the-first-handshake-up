// one.c - the simple DMA: a packet goes out of the memory and comes back
#include "one.h"
#include "zynq_lib.h"

enum { SIZE = 1000, PACKETS = 32 };
static uint32_t out[SIZE / 4] __attribute__((aligned(32)));
static uint32_t in[SIZE / 4 + 6] __attribute__((aligned(32)));
static uint64_t asleep;

// [wait
static void wait_for(uint32_t event) {
    uint64_t t = time_now();
    while (!(ONE_EVENTS & event)) wfi();     // sleep until it interrupts
    asleep += time_now() - t;
    ONE_EVENTS = event;                      // clear it for the next time
}
// ]wait

// [round
static void round_trip(void) {
    cache_clean(out, SIZE);                  // the DMA reads the memory
    cache_invalidate(in, sizeof in);
    ONE_RX_ADDRESS = (uint32_t)in;           // first the place,
    ONE_RX_ROOM = sizeof in;
    ONE_TX_ADDRESS = (uint32_t)out;          // then the packet
    ONE_TX_SIZE = SIZE;
    wait_for(EVENTS_RX);
    cache_invalidate(in, sizeof in);         // what the cache has guessed
}
// ]round

static uint32_t ns_each(uint64_t t) {
    return t * 1000 / (HZ_TIMER / 1000000) / PACKETS;
}

int main(void) {
    uart_init(115200);
    mmu_init();
    caches_on();
    gic_init();
    irq_connect(IRQ_PL0, 0, 8, LEVEL);       // it only ends the sleep:
    irqs_off();                              // no handler is called
    ONE_IRQ_ENABLE = EVENTS_RX;
    for (uint32_t i = 0; i < SIZE / 4; i++) out[i] = 0x01010101 * i;
    round_trip();
    uint32_t wrong = 0;
    for (uint32_t i = 0; i < SIZE / 4; i++) wrong += in[i] != out[i];
    print("%u bytes came back, %u words are wrong, status %x\n",
          ONE_RX_BYTES, wrong, ONE_STATUS);

    asleep = 0;
    uint64_t t = time_now();
    for (uint32_t k = 0; k < PACKETS; k++) round_trip();
    t = time_now() - t;
    print("one packet needs %u ns, the program works in %u of them\n",
          ns_each(t), ns_each(t - asleep));
    finish();
}
