// gic.c - the interrupt controller
#include "zynq_lib.h"

static handler_t handlers[IRQS];
volatile uint32_t irq_spurious;

// [init
void gic_init(void) {
    GICD_CTLR = 0;
    for (uint32_t n = 0; n < IRQS / 32; n++) {
        GICD_ICENABLER(n) = 0xFFFFFFFF;      // nothing is switched on
        GICD_ICPENDR(n) = 0xFFFFFFFF;        // nothing is waiting
    }
    GICC_PMR = 0xF8;                         // let all priorities through
    GICC_BPR = 0;
    GICC_CTLR = 1;
    GICD_CTLR = 1;
}
// ]init

// [connect
void irq_connect(uint32_t id, handler_t handler, uint32_t priority,
                 uint32_t kind) {
    handlers[id] = handler;
    GICD_PRIORITY(id) = priority << 3;       // 32 levels, 0 is the first
    if (id >= 32) {                          // the others are private
        GICD_TARGET(id) = 1;                 // to processor 0
        uint32_t shift = 2 * (id % 16);
        GICD_ICFGR(id / 16) = (GICD_ICFGR(id / 16) & ~(3u << shift))
                              | kind << shift;
    }
    GICD_ISENABLER(id / 32) = 1u << id % 32;
}

void irq_disable(uint32_t id) {
    GICD_ICENABLER(id / 32) = 1u << id % 32;
}
// ]connect

void irq_call(uint32_t id) {
    if (id < IRQS && handlers[id]) handlers[id]();
}

// [dispatch
void irq_dispatch(void) {
    uint32_t iar = GICC_IAR;                 // reading it is the answer
    uint32_t id = iar & 0x3FF;
    if (id >= IRQS) {
        irq_spurious++;                      // 1023: nothing waits
        return;
    }
    if (handlers[id]) handlers[id]();
    dsb();                                   // the source is quiet now
    GICC_EOIR = iar;
}
// ]dispatch
