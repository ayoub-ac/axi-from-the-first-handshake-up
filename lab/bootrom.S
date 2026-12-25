/* bootrom.S - how the BootROM leaves processor 1 (UG585, Chapter 6): a WFE, and then a jump to the address that stands in 0xFFFFFFF0.
   Before the start lab/run.py puts the address of the WFE itself there, so that every other event leads back to sleep. */
    .syntax unified
    .arm
    .global start
start:
    wfe
    ldr r1, =0xFFFFFFF0
    ldr pc, [r1]
