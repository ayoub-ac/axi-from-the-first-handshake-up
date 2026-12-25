// entry.c - how many instructions lie around a handler (only in the lab)
#include "zynq_lib.h"

static volatile uint32_t there;

static void on_soft(void) { there = GTIMER_LOW; }

// One step of the timer is five instructions of the lab. The sum of five
// runs that begin one instruction later each time is the exact number.
// [round
#define ROUND(nops) do {                                            \
    GTIMER_CTRL = 0;                                                \
    GTIMER_LOW = 0;                                                 \
    GTIMER_HIGH = 0;                                                \
    __asm__ volatile(                                               \
        "str %1, [%2]\n .rept " #nops "\n nop\n .endr\n"            \
        "str %3, [%4]\n ldr %0, [%5]"                               \
        : "=r"(back) : "r"(1), "r"(&GTIMER_CTRL),                   \
        "r"(1 << 16 | 5), "r"(&GICD_SGIR), "r"(&GTIMER_LOW)         \
        : "memory");                                                \
    to += there;                                                    \
    all += back;                                                    \
} while (0)
// ]round

int main(void) {
    uint32_t to = 0, all = 0, back;
    uart_init(115200);
    gic_init();
    irq_connect(5, on_soft, 16, EDGE);
    irqs_on();
    ROUND(0); ROUND(1); ROUND(2); ROUND(3); ROUND(4);
    irqs_off();
    print("from the event to the handler:   %u instructions\n", to - 1);
    print("from the handler to the program: %u instructions\n", all - to);
    finish();
}
