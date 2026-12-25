/* irq.S - what happens between an interrupt and the first line of C */
    .syntax unified
    .cpu cortex-a9
    .fpu vfpv3
    .arm
    .text
/* [entry */
    .global irq_entry
irq_entry:
    sub lr, lr, #4                     /* the instruction to go on with */
    srsdb sp!, #0x1f                   /* lr and spsr on the main stack */
    cps #0x1f                           /* from now on the main stack */
    push {r0-r3, r12, lr}               /* what a C function may change */
    and r1, sp, #4                     /* the stack in steps of 8 bytes */
    sub sp, sp, r1
    vpush {d0-d7}                       /* the same for floating point */
    vpush {d16-d31}
    vmrs r0, fpscr
    push {r0, r1}

    bl irq_dispatch

    pop {r0, r1}
    vmsr fpscr, r0
    vpop {d16-d31}
    vpop {d0-d7}
    add sp, sp, r1
    pop {r0-r3, r12, lr}
    rfeia sp!                           /* pc and cpsr in one step */
/* ]entry */
