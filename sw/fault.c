// fault.c - tells what has happened and stops
#include "zynq_lib.h"

// [cause
static const char *cause(uint32_t fsr) {
    switch ((fsr >> 10 & 1) << 4 | (fsr & 15)) {
    case 0x01: return "address not aligned";
    case 0x05: return "no translation for this megabyte";
    case 0x07: return "no translation for this page";
    case 0x08: return "nobody answers at this address";
    case 0x0D: return "not allowed (megabyte)";
    case 0x0F: return "not allowed (page)";
    case 0x16: return "an earlier access has failed";
    default:   return "see DFSR in the ARM manual";
    }
}
// ]cause

// [report
void fault_report(uint32_t kind, const uint32_t *r, uint32_t spsr) {
    static const char *names[] = {"", "undefined instruction",
        "supervisor call", "prefetch abort", "data abort"};
    uint32_t fsr = 0, far = 0;
    if (kind == 4) {
        __asm__ volatile("mrc p15, 0, %0, c5, c0, 0" : "=r"(fsr));
        __asm__ volatile("mrc p15, 0, %0, c6, c0, 0" : "=r"(far));
    } else if (kind == 3) {
        __asm__ volatile("mrc p15, 0, %0, c5, c0, 1" : "=r"(fsr));
        __asm__ volatile("mrc p15, 0, %0, c6, c0, 2" : "=r"(far));
    }
    print("\n*** %s at pc %08x, cpsr %08x\n", names[kind], r[13], spsr);
    if (kind >= 3)
        print("    %s: %s of %08x (fsr %x)\n", cause(fsr),
              kind == 3 ? "fetch" : fsr & 1 << 11 ? "write" : "read",
              far, fsr);
    for (int i = 0; i < 13; i++)
        print("%s%02d %08x", i % 4 ? "  r" : "\n    r", i, r[i]);
    print("  sp  %08x  lr  %08x\n", r[14], r[15]);
    finish();
}
// ]report
