/* start.S - the first instructions of every program */
    .syntax unified
    .cpu cortex-a9
    .fpu vfpv3
    .arm

/* [vectors */
    .section .vectors, "ax"
    .global vectors
vectors:
    ldr pc, =start
    ldr pc, =undefined_entry
    ldr pc, =svc_entry
    ldr pc, =prefetch_entry
    ldr pc, =abort_entry
    nop
    ldr pc, =irq_entry
    ldr pc, =fiq_entry
    .ltorg
/* ]vectors */

    .weak undefined_entry, svc_entry, prefetch_entry, abort_entry
    .weak irq_entry, fiq_entry
undefined_entry:
svc_entry:
prefetch_entry:
abort_entry:
irq_entry:
fiq_entry:
    b .

/* [first */
    .text
    .global start
start:
    cpsid if                            /* no interrupts */
    mrc p15, 0, r0, c0, c0, 5           /* which processor? */
    ands r0, r0, #3
    bne park

    mrc p15, 0, r0, c1, c0, 0  /* MMU and caches off */
    bic r0, r0, #0x1000
    bic r0, r0, #0x0800
    bic r0, r0, #0x0005
    mcr p15, 0, r0, c1, c0, 0
    ldr r0, =vectors                    /* where the exceptions go */
    mcr p15, 0, r0, c12, c0, 0
/* ]first */

/* [stacks */
    cps #0x12                           /* one stack for each mode */
    ldr sp, =stack_irq
    cps #0x13
    ldr sp, =stack_svc
    cps #0x17
    ldr sp, =stack_abort
    cps #0x1b
    ldr sp, =stack_undefined
    cps #0x1f
    ldr sp, =stack_main
/* ]stacks */

/* [rest */
    mov r0, #0x00f00000                 /* floating-point unit on */
    mcr p15, 0, r0, c1, c0, 2
    isb
    mov r0, #0x40000000
    vmsr fpexc, r0

    ldr r0, =bss_start               /* variables without a value: zero */
    ldr r1, =bss_end
    mov r2, #0
1:  cmp r0, r1
    strlo r2, [r0], #4
    blo 1b

    bl main
2:  wfi
    b 2b

park:
    wfe
    b park
/* ]rest */
