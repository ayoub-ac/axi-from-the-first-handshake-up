// cache.c - switches the caches on and keeps memory and caches the same
#include "zynq_lib.h"

// [l1
static void l1_invalidate(void) {
    for (uint32_t way = 0; way < 4; way++)
        for (uint32_t set = 0; set < 256; set++)
            __asm__ volatile("mcr p15, 0, %0, c7, c6, 2"
                             :: "r"(way << 30 | set << 5));
    __asm__ volatile("mcr p15, 0, %0, c7, c5, 0" :: "r"(0));  // code
    __asm__ volatile("mcr p15, 0, %0, c7, c5, 6" :: "r"(0));  // jumps
    dsb();
}
// ]l1

// [l2
static void l2_on(void) {
    L2_CTRL = 0;
    SLCR_UNLOCK = 0xDF0D;
    L2_RAM = 0x00020202;                     // UG585 demands it
    SLCR_LOCK = 0x767B;
    L2_AUX |= 1 << 30 | 1 << 29 | 1 << 28 | 1 << 22;
    L2_TAG_LATENCY = 0x111;
    L2_DATA_LATENCY = 0x121;
    L2_INV_WAY = 0xFFFF;                     // all ways are empty
    while (L2_INV_WAY & 0xFFFF);
    L2_SYNC = 0;
    L2_CTRL = 1;
}
// ]l2

// [on
void caches_on(void) {                       // after mmu_init()
    uint32_t r;
    l1_invalidate();
    SCU_INVALIDATE = 0xFFFF;
    SCU_CTRL |= 1;
    __asm__ volatile("mrc p15, 0, %0, c1, c0, 1" : "=r"(r));
    r |= 1 << 6 | 1 << 0;                    // take part in coherence
    __asm__ volatile("mcr p15, 0, %0, c1, c0, 1" :: "r"(r));
    l2_on();
    __asm__ volatile("mrc p15, 0, %0, c1, c0, 0" : "=r"(r));
    r |= 1 << 12 | 1 << 11 | 1 << 2;         // code, branches, data
    __asm__ volatile("mcr p15, 0, %0, c1, c0, 0" :: "r"(r));
    isb();
}
// ]on

// [range
void cache_clean(const void *from, uint32_t bytes) {
    uint32_t first = (uint32_t)from & ~31u, end = (uint32_t)from + bytes;
    for (uint32_t a = first; a < end; a += 32)
        __asm__ volatile("mcr p15, 0, %0, c7, c10, 1" :: "r"(a));
    dsb();                                   // L1 has written to L2
    for (uint32_t a = first; a < end; a += 32) L2_CLEAN_PA = a;
    L2_SYNC = 0;                             // L2 has written to DDR
    dsb();
}

void cache_invalidate(void *from, uint32_t bytes) {
    uint32_t first = (uint32_t)from & ~31u, end = (uint32_t)from + bytes;
    for (uint32_t a = first; a < end; a += 32) L2_INV_PA = a;
    L2_SYNC = 0;
    dsb();
    for (uint32_t a = first; a < end; a += 32)
        __asm__ volatile("mcr p15, 0, %0, c7, c6, 1" :: "r"(a));
    dsb();
}
// ]range
