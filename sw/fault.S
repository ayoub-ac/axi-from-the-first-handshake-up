/* fault.S - keeps the registers of a program that has fallen */
    .syntax unified
    .cpu cortex-a9
    .arm
    .text
/* [entry */
    .macro fault name, kind, back
    .global \name
\name:
    sub lr, lr, #\back                  /* the instruction that fell */
    sub sp, sp, #8                      /* a stack of its own */
    stmia sp, {sp, lr}^                 /* those of the program */
    push {r0-r12, lr}                   /* 16 words together */
    mov r0, #\kind
    mov r1, sp
    mrs r2, spsr
    b fault_report
    .endm

    fault undefined_entry, 1, 4
#ifndef RTOS                            /* there it is a tool */
    fault svc_entry,       2, 4
#endif
    fault prefetch_entry,  3, 4
    fault abort_entry,     4, 8
/* ]entry */
