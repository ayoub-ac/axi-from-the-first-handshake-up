// zynq_lib.h - what the small library of the book offers
#pragma once
#include <stdint.h>
#include "zynq.h"

// uart.c and print.c
void uart_init(uint32_t baud);
void uart_put(char c);
int uart_get(void);                          // -1: nothing there
void uart_flush(void);
void print(const char *format, ...);        // %d %u %x %s %c with a width
void finish(void) __attribute__((noreturn));  // the end of a run

// gic.c
typedef void (*handler_t)(void);
enum { LEVEL = 1, EDGE = 3 };
void gic_init(void);
void irq_connect(uint32_t id, handler_t handler, uint32_t priority,
                 uint32_t kind);
void irq_disable(uint32_t id);
void irq_call(uint32_t id);                  // for FreeRTOS

// timer.c
void tick_start(uint32_t hz, handler_t handler);
uint64_t time_now(void);                     // steps of HZ_TIMER
void delay_us(uint32_t us);

// mmu.c
// what a megabyte is for; COMMON: memory without a cache
enum rule { NOTHING, CODE, DATA, COMMON };
void mmu_init(void);
void mmu_rule(uint32_t megabyte, enum rule rule);

// cache.c
void caches_on(void);                        // after mmu_init()
void cache_clean(const void *from, uint32_t bytes);
void cache_invalidate(void *from, uint32_t bytes);

// [cp15
#define irqs_on()  __asm__ volatile("cpsie i" ::: "memory")
#define irqs_off() __asm__ volatile("cpsid i" ::: "memory")
#define aborts_on() __asm__ volatile("cpsie a" ::: "memory")
#define wfi()      __asm__ volatile("wfi")
#define dsb()      __asm__ volatile("dsb" ::: "memory")
#define dmb()      __asm__ volatile("dmb" ::: "memory")
#define isb()      __asm__ volatile("isb" ::: "memory")
// ]cp15
