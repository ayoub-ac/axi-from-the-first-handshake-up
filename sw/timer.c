// timer.c - a tick from the private timer, the time from the global timer
#include "zynq_lib.h"

static handler_t on_tick;

// [tick
static void tick_irq(void) {
    PTIMER_ISR = 1;                          // answer the timer
    on_tick();
}

void tick_start(uint32_t hz, handler_t handler) {
    on_tick = handler;
    PTIMER_CTRL = 0;
    PTIMER_LOAD = HZ_TIMER / hz - 1;
    PTIMER_ISR = 1;
    irq_connect(IRQ_PRIVATE_TIMER, tick_irq, 16, EDGE);
    PTIMER_CTRL = 1 << 2 | 1 << 1 | 1 << 0;  // interrupt, reload, run
}
// ]tick

// [now
uint64_t time_now(void) {
    uint32_t high, low;
    if (!(GTIMER_CTRL & 1)) GTIMER_CTRL = 1;
    do {
        high = GTIMER_HIGH;
        low = GTIMER_LOW;
    } while (high != GTIMER_HIGH);           // the low half ran over
    return (uint64_t)high << 32 | low;
}

void delay_us(uint32_t us) {
    uint64_t end = time_now() + (uint64_t)us * (HZ_TIMER / 1000000);
    while (time_now() < end);
}
// ]now
