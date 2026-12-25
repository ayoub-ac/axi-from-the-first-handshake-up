// record.c - the recorder beside the processor: packets of the
// converters arrive in the memory, and the program works with them
#include "ring.h"

// [packet
enum { RING = 8, SAMPLES = 256, PACKETS = 12 };
struct packet {
    uint32_t number;
    int16_t temperature;                     // sixteenths of a degree
    uint16_t lost;                           // packets, by the FIFO
    uint64_t clocks;                         // of the first sample
    uint16_t sample[SAMPLES][2];
};
// ]packet
static struct packet buffer[RING] __attribute__((aligned(64)));
static volatile uint32_t arrived;
static uint32_t expected, gaps, failed;
static uint32_t low = 0xFFFF, high, sum;
static int32_t temperature;

// [work
static void work(const struct packet *p) {
    gaps += p->number - expected;
    expected = p->number + 1;
    temperature = p->temperature;
    for (uint32_t i = 0; i < SAMPLES; i++) {
        uint32_t v = p->sample[i][0];
        if (v < low) low = v;
        if (v > high) high = v;
        sum += v;
    }
}

static void dma_irq(void) {
    uint32_t state;
    struct packet *p;
    DMA_EVENTS = DMA_EVENTS;
    while ((p = ring_get(&rx, &state))) {
        cache_invalidate(p, sizeof *p);
        if (state == sizeof *p) work(p);
        else failed++;                       // too long, too short, error
        arrived++;
        ring_put(&rx, p, sizeof *p);
    }
}
// ]work

int main(void) {
    uart_init(115200);
    mmu_init();
    mmu_rule(0x1F0, COMMON);
    caches_on();
    gic_init();
    irq_connect(IRQ_PL0, dma_irq, 8, LEVEL);
    rings_init((struct descriptor *)0x1F000000, RING);
    for (uint32_t i = 0; i < RING; i++) {
        cache_invalidate(&buffer[i], sizeof buffer[i]);
        ring_put(&rx, &buffer[i], sizeof buffer[i]);
    }
    DMA_IRQ_COUNT = 2;
    DMA_IRQ_TIME = 100000;                   // 1 ms: do not wait longer
    DMA_IRQ_ENABLE = EVENTS_RX | EVENTS_ERROR;
    irqs_on();
    DMA_CONTROL |= CONTROL_RUN;
    while (arrived < PACKETS) wfi();
    DMA_CONTROL &= ~CONTROL_RUN;
    irqs_off();
    print("%u packets, %u missing, %u failed\n", arrived, gaps, failed);
    print("channel 0: %u to %u, mean %u\n", low, high,
          sum / (arrived * SAMPLES));
    print("temperature %d.%d degrees\n", temperature / 16,
          temperature % 16 * 10 / 16);
    finish();
}
