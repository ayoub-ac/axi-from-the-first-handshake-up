/* ddr.ld - a program in the DDR memory, from 1 MB on */
ENTRY(start)
MEMORY { ddr (rwx) : ORIGIN = 0x00100000, LENGTH = 511M }
SECTIONS
{
  .text   : { KEEP(*(.vectors)) *(.text*) } > ddr
  .rodata : { *(.rodata*) . = ALIGN(4); } > ddr
  .data   : { *(.data*) . = ALIGN(4); } > ddr
  .bss (NOLOAD) : {
    . = ALIGN(4); bss_start = .;
    *(.bss*) *(COMMON)
    . = ALIGN(4); bss_end = .;
  } > ddr
  .stack (NOLOAD) : {
    . = ALIGN(8);
    . += 4K;  stack_irq = .;
    . += 4K;  stack_svc = .;
    . += 1K;  stack_abort = .;
    . += 1K;  stack_undefined = .;
    . += 16K; stack_main = .;
  } > ddr
  /DISCARD/ : { *(.ARM.*) *(.comment) }
}
ASSERT((vectors & 31) == 0, "the vectors need a multiple of 32")
