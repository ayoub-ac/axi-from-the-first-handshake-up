// mmu.c - the translation table: one entry for each megabyte
#include "zynq_lib.h"

// [kinds
enum {
    SECTION = 2, XN = 1 << 4, SHARED = 1 << 16,
    RW = 3 << 10, RO = 1 << 15 | 1 << 10,
    NORMAL = 1 << 12 | 1 << 3 | 1 << 2,      // TEX 1, C, B: write back
    DEVICE = 1 << 2,                         // B alone
    UNCACHED = 1 << 12,                      // TEX 1 alone
};
// ]kinds

static uint32_t table[4096] __attribute__((aligned(16384)));

// [fill
static void area(uint32_t first, uint32_t last, uint32_t kind) {
    for (uint32_t mb = first; mb <= last; mb++)
        table[mb] = mb << 20 | kind;
}

void mmu_init(void) {
    uint32_t memory = SECTION | RW | SHARED | NORMAL;
    uint32_t device = SECTION | RW | DEVICE | XN;
    area(0x001, 0x1FF, memory);              // DDR, without page 0
    area(0x400, 0xBFF, device);              // the PL
    area(0xE00, 0xE02, device);              // UART, GPIO, SD ...
    area(0xF80, 0xF8F, device);              // SLCR, timers, GIC
    area(0xFFF, 0xFFF, memory);              // on-chip memory
// ]fill
// [on
    dsb();
    __asm__ volatile(
        "mcr p15, 0, %0, c2, c0, 0\n"        // where the table is
        "mcr p15, 0, %1, c2, c0, 2\n"        // only this one table
        "mcr p15, 0, %2, c3, c0, 0\n"        // domain 0 obeys the table
        "mcr p15, 0, %1, c8, c7, 0\n"        // forget old translations
        "dsb\n isb\n"
        "mrc p15, 0, r0, c1, c0, 0\n"
        "orr r0, r0, #1\n"                   // M: from here on
        "mcr p15, 0, r0, c1, c0, 0\n"
        "isb" :: "r"(table), "r"(0), "r"(1) : "r0", "memory");
    aborts_on();                             // late errors of the bus too
// ]on
}

// [rule
void mmu_rule(uint32_t mb, enum rule rule) {
    static const uint32_t kinds[] = {
        [CODE] = SECTION | RO | SHARED | NORMAL,
        [DATA] = SECTION | RW | SHARED | NORMAL | XN,
        [COMMON] = SECTION | RW | SHARED | UNCACHED | XN};
    table[mb] = rule == NOTHING ? 0 : mb << 20 | kinds[rule];
    dsb();                                   // the entry is written
    __asm__ volatile("mcr p15, 0, %0, c8, c7, 1" :: "r"(mb << 20));
    dsb();                                   // the old one is forgotten
    isb();
}
// ]rule
